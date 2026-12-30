"""Install Sandbox Service on its AKS cluster from a Kubernetes Job.

Terraform runs this file as a Job on the sandbox cluster's system node (Azure
CLI image), with the installer identity through Workload Identity. It is a port
of the AWS module's installer (terraform-aws-braintrust-data-plane
modules/sandbox-service).

Usage: installer.py apply | delete | post-render
Configuration: SANDBOX_INSTALLER_CONFIG (JSON, see bootstrap.tf).
Terraform selects delete mode when sandbox_service_drain is set. This drains
the workers and uninstalls the release before infrastructure removal.

Private keys stay in Key Vault and the cluster. The internal credential command
is invoked only by Helm and writes the ExecCredential to its stdout pipe.
"""
import base64
import datetime
import hashlib
import io
import json
import os
import re
import ssl
import subprocess
import sys
import tarfile
import tempfile
import time
import urllib.error
import urllib.request
from pathlib import Path

TLS_SECRET_FIELDS = ("cert", "key", "ca_cert")
# Earlier module revisions seeded each secret with this value. Treat it as absent.
PLACEHOLDER = "pending-installer"
WORKER_STATEFULSET = "sandbox-service"
RELEASE_NAME = "sandbox-service"
CONTROLLER_DEPLOYMENT = "sandbox-worker-controller"
CONTROLLER_CONTAINER = "worker-controller"
# Microsoft Entra server application shared by every AKS cluster.
AKS_AAD_SERVER_APP = "6dae42f8-4368-4678-94ff-3960e28e3630"
EXTERNAL_DNS_CONFIG_SECRET = "external-dns-azure"
WORKLOAD_IDENTITY_LABEL = "azure.workload.identity/use"
WORKLOAD_IDENTITY_CLIENT_ID = "azure.workload.identity/client-id"

# Azure exposes local temporary NVMe disks raw, with this model string
# ("Microsoft NVMe Direct Disk" and "... v2"). Remote OS and data disks report
# other models. The worker image's node-init formats them as XFS.
NODE_PREP_SCRIPT = r"""set -euo pipefail
if [ -w /proc/sys/kernel/io_uring_disabled ]; then
  echo 2 > /proc/sys/kernel/io_uring_disabled
else
  echo "kernel.io_uring_disabled is unavailable on this kernel" >&2
fi
devices=()
for block in /sys/block/nvme*n*; do
  [ -r "$block/device/model" ] || continue
  case "$(cat "$block/device/model")" in
    *"NVMe Direct Disk"*) devices+=("/dev/$(basename "$block")") ;;
  esac
done
if [ "${#devices[@]}" -eq 0 ]; then
  echo "no local NVMe disks found; use a worker VM size with local NVMe storage" >&2
  exit 1
fi
export DEVICES="${devices[*]}"
exec /usr/local/bin/sandbox-service-node-init
"""

ROLLOUT_ERROR = (
    "Sandbox Service workers are not ready yet. The worker controller is still rolling them out, "
    "and after a worker pool replacement it is still moving workers off the old pool, which keeps "
    "running until they finish. Run the apply again to resume waiting."
)

DRAINING_ERROR = (
    "Sandbox Service workers are still draining active sandboxes. Terraform has not deleted the "
    "cluster. Retry once the sandbox-rollout ConfigMap in the {namespace} namespace "
    "reports the drain complete."
)


def log(message):
    print(message, file=sys.stderr, flush=True)


def download(url, sha256, timeout=60):
    if not re.fullmatch(r"[0-9a-f]{64}", sha256 or ""):
        raise RuntimeError(f"Missing SHA-256 pin for {url}")
    with urllib.request.urlopen(url, timeout=timeout) as response:
        data = response.read()
    if hashlib.sha256(data).hexdigest() != sha256:
        raise RuntimeError(f"Checksum mismatch for {url}")
    return data


def private_file(path, value):
    path.write_text(value)
    path.chmod(0o600)
    return str(path)


class Login:
    """Sign the Azure CLI in with the Job's Workload Identity token.

    The CLI cannot refresh a federated sign-in, and an install can outlast the
    access token, so it signs in again after refresh_seconds. Outside a pod
    (no AZURE_FEDERATED_TOKEN_FILE) it uses the CLI's existing sign-in.
    """

    refresh_seconds = 1800
    # A new federated credential can take minutes to reach Entra ID.
    wait_seconds = 600

    def __init__(self, environ=None, runner=None, clock=None, sleep=None):
        self.environ = os.environ if environ is None else environ
        self.runner = runner or (lambda command: subprocess.run(command, capture_output=True, text=True, check=False))
        self.clock = clock or time.monotonic
        self.sleep = sleep or time.sleep
        self.at = None

    def __call__(self):
        token_file = self.environ.get("AZURE_FEDERATED_TOKEN_FILE")
        if not token_file or (self.at is not None and self.clock() - self.at < self.refresh_seconds):
            return
        deadline = self.clock() + self.wait_seconds
        while True:
            result = self.runner([
                "az", "login", "--service-principal",
                "--username", self.environ["AZURE_CLIENT_ID"],
                "--tenant", self.environ["AZURE_TENANT_ID"],
                "--federated-token", Path(token_file).read_text().strip(),
                "--allow-no-subscriptions", "--only-show-errors", "-o", "none",
            ])
            if not result.returncode:
                self.at = self.clock()
                return
            if self.clock() >= deadline:
                raise RuntimeError(f"Azure sign-in with the installer identity failed: {result.stderr[-2000:]}")
            log("Waiting for the installer's federated credential")
            self.sleep(10)


login = Login()


def az(*args, parse=True):
    login()
    result = subprocess.run(["az", *args, "--only-show-errors", "-o", "json"], capture_output=True, text=True, check=False)
    if result.returncode:
        raise RuntimeError(f"az {args[0]} {args[1] if len(args) > 1 else ''} failed: {result.stderr[-2000:]}")
    return json.loads(result.stdout) if parse and result.stdout.strip() else None


class Secrets:
    """Key Vault secrets through the Azure CLI, which runs as the script identity."""

    # New Key Vault role assignments can take minutes to apply.
    rbac_wait_seconds = 600

    def __init__(self, vault):
        self.vault = vault

    def _secret(self, *args):
        deadline = time.monotonic() + self.rbac_wait_seconds
        while True:
            login()
            result = subprocess.run(
                ["az", "keyvault", "secret", *args, "--vault-name", self.vault, "--only-show-errors", "-o", "json"],
                capture_output=True, text=True, check=False,
            )
            if not result.returncode or "Forbidden" not in result.stderr or time.monotonic() >= deadline:
                return result
            log("Waiting for Key Vault access")
            time.sleep(10)

    def read(self, name):
        return self.read_versioned(name)[0]

    def read_versioned(self, name):
        result = self._secret("show", "--name", name)
        if result.returncode:
            if "SecretNotFound" in result.stderr or "was not found" in result.stderr:
                return None, None
            raise RuntimeError(f"Reading Key Vault secret {name} failed: {result.stderr[-2000:]}")
        secret = json.loads(result.stdout)
        value = secret.get("value")
        return (None if value in (None, "", PLACEHOLDER) else value), secret.get("id")

    def write(self, name, value):
        with tempfile.NamedTemporaryFile("w", delete=False) as handle:
            handle.write(value)
            path = handle.name
        try:
            os.chmod(path, 0o600)
            result = self._secret("set", "--name", name, "--file", path, "--encoding", "utf-8")
            if result.returncode:
                raise RuntimeError(f"Writing Key Vault secret {name} failed: {result.stderr[-2000:]}")
        finally:
            os.unlink(path)


# TLS -------------------------------------------------------------------------


def _pem(cert, key):
    from cryptography.hazmat.primitives import serialization

    return {
        "cert": cert.public_bytes(serialization.Encoding.PEM).decode(),
        "key": key.private_bytes(
            serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8, serialization.NoEncryption()
        ).decode(),
    }


def _certificate(subject, issuer, issuer_key, public_key, extensions):
    from cryptography import x509
    from cryptography.hazmat.primitives import hashes

    now = datetime.datetime.now(datetime.timezone.utc)
    builder = (
        x509.CertificateBuilder()
        .subject_name(subject)
        .issuer_name(issuer)
        .public_key(public_key)
        .add_extension(x509.SubjectKeyIdentifier.from_public_key(public_key), critical=False)
        .add_extension(x509.AuthorityKeyIdentifier.from_issuer_public_key(issuer_key.public_key()), critical=False)
        .serial_number(x509.random_serial_number())
        .not_valid_before(now - datetime.timedelta(minutes=5))
        .not_valid_after(now + datetime.timedelta(days=3650))
    )
    for extension, critical in extensions:
        builder = builder.add_extension(extension, critical=critical)
    return builder.sign(issuer_key, hashes.SHA256())


def _name(common_name):
    from cryptography import x509
    from cryptography.x509.oid import NameOID

    return x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, common_name)])


def _key_usage(**enabled):
    from cryptography import x509

    fields = ("digital_signature", "content_commitment", "key_encipherment", "data_encipherment",
              "key_agreement", "key_cert_sign", "crl_sign", "encipher_only", "decipher_only")
    return x509.KeyUsage(**{field: enabled.get(field, False) for field in fields})


def create_ca(name):
    from cryptography import x509
    from cryptography.hazmat.primitives.asymmetric import ec

    key = ec.generate_private_key(ec.SECP256R1())
    subject = _name(name)
    cert = _certificate(subject, subject, key, key.public_key(), [
        (x509.BasicConstraints(ca=True, path_length=None), True),
        (_key_usage(key_cert_sign=True, crl_sign=True), True),
    ])
    return _pem(cert, key)


def create_identity(ca, name, hostname=None):
    from cryptography import x509
    from cryptography.hazmat.primitives import serialization
    from cryptography.hazmat.primitives.asymmetric import ec
    from cryptography.x509.oid import ExtendedKeyUsageOID

    ca_key = serialization.load_pem_private_key(ca["key"].encode(), password=None)
    ca_cert = x509.load_pem_x509_certificate(ca["cert"].encode())
    key = ec.generate_private_key(ec.SECP256R1())
    extensions = [
        (x509.BasicConstraints(ca=False, path_length=None), True),
        (_key_usage(digital_signature=True), True),
    ]
    if hostname:
        extensions += [
            (x509.ExtendedKeyUsage([ExtendedKeyUsageOID.SERVER_AUTH]), False),
            (x509.SubjectAlternativeName([x509.DNSName(hostname)]), False),
        ]
    else:
        extensions.append((x509.ExtendedKeyUsage([ExtendedKeyUsageOID.CLIENT_AUTH]), False))
    cert = _certificate(_name(name), ca_cert.subject, ca_key, key.public_key(), extensions)
    return _pem(cert, key)


def tls_bundles(secrets, names, hostname):
    """Create persistent CAs once, then reuse valid bundles. Matches the AWS and GKE installers."""
    seed_value = secrets.read(names["seed"])
    if seed_value is None:
        seed = {kind: create_ca("sandbox-" + kind + "-ca") for kind in ("server", "client")}
        secrets.write(names["seed"], json.dumps(seed))
    else:
        seed = json.loads(seed_value)
    bundles = {}
    for kind, peer in (("server", "client"), ("client", "server")):
        existing = secrets.read(names[kind])
        if existing is not None:
            bundle = json.loads(existing)
            if not all(isinstance(bundle.get(field), str) and bundle[field] for field in TLS_SECRET_FIELDS):
                raise RuntimeError("Stored TLS bundle is invalid; refusing to replace it")
            if bundle["ca_cert"] != seed[peer]["cert"]:
                raise RuntimeError("Stored TLS trust roots differ; refusing to rotate them")
            if kind == "client" or bundle.get("hostname") == hostname:
                bundles[kind] = bundle
                continue
        bundle = create_identity(seed[kind], "sandbox-" + kind, hostname if kind == "server" else None)
        bundle["ca_cert"] = seed[peer]["cert"]
        if kind == "server":
            bundle["hostname"] = hostname
        secrets.write(names[kind], json.dumps(bundle))
        bundles[kind] = bundle
    # Loop Runtime mounts these three through the Key Vault CSI driver, which
    # maps whole secrets to files and cannot split the JSON bundle.
    client = bundles["client"]
    for field, name in (("cert", "client_cert"), ("key", "client_key"), ("ca_cert", "server_ca")):
        if secrets.read(names[name]) != client[field]:
            secrets.write(names[name], client[field])
    return bundles


def tls_revision(bundles):
    return hashlib.sha256((bundles["server"]["cert"] + bundles["client"]["cert"]).encode()).hexdigest()


# Kubernetes ------------------------------------------------------------------


class Token:
    """Entra ID token for the AKS server application, refreshed before expiry."""

    def __init__(self, fetch=None):
        self.fetch = fetch or (lambda: az("account", "get-access-token", "--resource", AKS_AAD_SERVER_APP))
        self.value = None
        self.expires = 0.0

    def __call__(self):
        if self.value is None or time.time() > self.expires - 300:
            token = self.fetch()
            self.value = token["accessToken"]
            self.expires = float(token.get("expires_on") or time.time() + 1800)
        return self.value


class Kube:
    def __init__(self, endpoint, ca_file, token_source):
        self.endpoint = endpoint
        self.context = ssl.create_default_context(cafile=ca_file)
        self.token_source = token_source

    def request(self, path, method="GET", body=None, missing=False, content_type="application/json"):
        deadline = time.monotonic() + 300
        while True:
            request = urllib.request.Request(
                self.endpoint + path,
                data=None if body is None else json.dumps(body).encode(),
                method=method,
                headers={"Authorization": "Bearer " + self.token_source(), "Content-Type": content_type},
            )
            try:
                with urllib.request.urlopen(request, timeout=30, context=self.context) as response:
                    return json.load(response)
            except urllib.error.HTTPError as error:
                if error.code == 404 and missing:
                    return None
                # 401 and 403 cover Azure RBAC propagation on a new cluster.
                if error.code not in (401, 403, 429, 500, 502, 503, 504) or time.monotonic() >= deadline:
                    raise RuntimeError(f"Kubernetes API request failed ({error.code} {method} {path})") from None
                time.sleep(5)
            except (urllib.error.URLError, ConnectionError, TimeoutError):
                # Private DNS and the API endpoint can lag a new cluster.
                if time.monotonic() >= deadline:
                    raise
                time.sleep(5)


def kube_upsert(kube, namespace, name, data):
    path = f"/api/v1/namespaces/{namespace}/secrets/{name}"
    previous = kube.request(path, missing=True)
    metadata = {"name": name, "namespace": namespace}
    if previous:
        for field in ("resourceVersion", "annotations", "labels", "ownerReferences"):
            if field in previous["metadata"]:
                metadata[field] = previous["metadata"][field]
    body = {"apiVersion": "v1", "kind": "Secret", "metadata": metadata, "type": "Opaque",
            "data": {key: base64.b64encode(value.encode()).decode() for key, value in data.items()}}
    if previous:
        kube.request(path, "PUT", body)
    else:
        kube.request(f"/api/v1/namespaces/{namespace}/secrets", "POST", body)


def wait_for_workers(kube, namespace, replicas, deadline):
    # Helm skips readiness for OnDelete StatefulSets; the worker controller owns replacement.
    path = f"/apis/apps/v1/namespaces/{namespace}/statefulsets/{WORKER_STATEFULSET}"
    while True:
        workload = kube.request(path)
        status, desired = workload.get("status", {}), workload["spec"]["replicas"]
        capacity_ready = desired == 0 if replicas == 0 else desired >= replicas
        if (status.get("observedGeneration", 0) >= workload["metadata"]["generation"]
                and capacity_ready
                and all(status.get(field, 0) == desired for field in ("replicas", "updatedReplicas", "readyReplicas"))):
            return
        if time.monotonic() >= deadline:
            raise TimeoutError("Worker replicas did not become ready")
        time.sleep(5)


def request_drain(kube, namespace):
    """Set the worker controller's target to zero; it drains workers before removing them."""
    path = f"/apis/apps/v1/namespaces/{namespace}/deployments/{CONTROLLER_DEPLOYMENT}"
    deployment = kube.request(path, missing=True)
    if deployment is None:
        return False
    containers = [c for c in deployment["spec"]["template"]["spec"]["containers"] if c["name"] == CONTROLLER_CONTAINER]
    if len(containers) != 1:
        raise RuntimeError("Sandbox Service worker controller container not found")
    args = containers[0].get("args", [])
    if "--replicas=0" in args:
        return True
    if not any(arg.startswith("--replicas=") for arg in args):
        raise RuntimeError("Sandbox Service worker controller has no replica argument")
    containers[0]["args"] = ["--replicas=0" if arg.startswith("--replicas=") else arg for arg in args]
    kube.request(path, "PUT", deployment)
    return True


# Helm ------------------------------------------------------------------------


def chart_sha256(chart_url):
    # Published chart URLs embed the archive digest: .../sandbox-service/<sha256>/<name>.tgz
    match = re.fullmatch(r"https://[a-z0-9.-]+/sandbox-service/([0-9a-f]{64})/[A-Za-z0-9._-]+\.tgz", chart_url)
    if not match:
        raise RuntimeError("Chart URL must embed its SHA-256 digest")
    return match.group(1)


def helm_binary(config, directory):
    archive = download(config["helm"]["url"], config["helm"]["sha256"])
    with tarfile.open(fileobj=io.BytesIO(archive), mode="r:gz") as tar:
        helm = directory / "helm"
        helm.write_bytes(tar.extractfile("linux-amd64/helm").read())
        helm.chmod(0o700)
    return helm


def helm_credential():
    """Give client-go a renewable credential for upgrades and atomic rollbacks."""
    token = Token()
    value = token()
    expiry = datetime.datetime.fromtimestamp(token.expires - 300, datetime.timezone.utc)
    return {
        "apiVersion": "client.authentication.k8s.io/v1",
        "kind": "ExecCredential",
        "status": {"token": value, "expirationTimestamp": expiry.isoformat()},
    }


def helm(binary, kubeconfig, *args):
    return subprocess.run([str(binary), *args], env={**os.environ, "KUBECONFIG": kubeconfig, "HOME": str(Path(kubeconfig).parent)},
                          capture_output=True, text=True, check=False)


def release_values(config, revision):
    values = json.loads(json.dumps(config["helm_values"]))
    values["tlsRevision"] = revision
    # Node preparation runs the worker image's node-init; the post-renderer
    # points it at Azure's local NVMe disks.
    values["nodePrep"] = {"enabled": True}
    return values


def post_render(documents, config):
    """Adapt the published chart to AKS without forking it.

    - Worker node preparation finds Azure local NVMe disks and disables io_uring.
    - external-dns authenticates with Workload Identity through azure.json.
    """
    dns = config["external_dns"]
    found = {"node-prep": False, "external-dns": False}
    for document in documents:
        if not isinstance(document, dict):
            continue
        kind, name = document.get("kind"), document.get("metadata", {}).get("name")
        if kind == "StatefulSet" and name == WORKER_STATEFULSET:
            for container in document["spec"]["template"]["spec"].get("initContainers", []):
                if container["name"] == "node-prep":
                    container["command"] = ["/bin/bash", "-c", NODE_PREP_SCRIPT]
                    found["node-prep"] = True
        elif kind == "Deployment" and name == "external-dns":
            template = document["spec"]["template"]
            template.setdefault("metadata", {}).setdefault("labels", {})[WORKLOAD_IDENTITY_LABEL] = "true"
            spec = template["spec"]
            spec.setdefault("volumes", []).append({
                "name": "azure-config",
                "secret": {"secretName": EXTERNAL_DNS_CONFIG_SECRET, "defaultMode": 0o444},
            })
            for container in spec["containers"]:
                if container["name"] == "external-dns":
                    container.setdefault("volumeMounts", []).append(
                        {"name": "azure-config", "mountPath": "/etc/kubernetes", "readOnly": True})
            found["external-dns"] = True
        elif kind == "ServiceAccount" and name == "external-dns":
            document["metadata"].setdefault("annotations", {})[WORKLOAD_IDENTITY_CLIENT_ID] = dns["client_id"]
    missing = [part for part, seen in found.items() if not seen]
    if missing:
        raise RuntimeError(f"Sandbox Service chart is missing expected resources: {', '.join(missing)}")
    return documents


def external_dns_config(config):
    dns = config["external_dns"]
    return json.dumps({
        "tenantId": dns["tenant_id"],
        "subscriptionId": dns["subscription_id"],
        "resourceGroup": dns["resource_group"],
        "aadClientId": dns["client_id"],
        "useWorkloadIdentityExtension": True,
    })


def cluster_access(config, directory):
    """The in-cluster API Service and the cluster CA. The Job mounts no service account token."""
    kubernetes = config["kubernetes"]
    return kubernetes["server"], private_file(directory / "cluster-ca.pem", kubernetes["ca"])


def uninstall(config, kube, binary, kubeconfig):
    """Request a drain, then uninstall. The chart's pre-delete hook refuses while workers are busy."""
    namespace = config["namespace"]
    status = helm(binary, kubeconfig(), "status", RELEASE_NAME, "--namespace", namespace)
    if status.returncode:
        if "release: not found" in status.stderr:
            log("Sandbox Service is not installed")
            return {}
        raise RuntimeError(f"Sandbox Service status check failed (exit {status.returncode}): {status.stderr[-2000:]}")
    deadline = time.monotonic() + config["helm_timeout_seconds"]
    log("Requesting a worker drain")
    if request_drain(kube, namespace):
        try:
            wait_for_workers(kube, namespace, 0, deadline)
        except TimeoutError:
            raise RuntimeError(DRAINING_ERROR.format(namespace=namespace)) from None
    log("Uninstalling Sandbox Service")
    result = helm(binary, kubeconfig(), "uninstall", RELEASE_NAME, "--namespace", namespace,
                  "--wait", "--timeout", f"{max(60, int(deadline - time.monotonic()))}s")
    if result.returncode:
        if "check-drained" in result.stderr or "pre-delete" in result.stderr:
            raise RuntimeError(DRAINING_ERROR.format(namespace=namespace))
        raise RuntimeError(f"Sandbox Service uninstall failed (exit {result.returncode}): {result.stderr[-2000:]}")
    return {"release": RELEASE_NAME, "namespace": namespace, "uninstalled": True}


def read_license(config):
    license_key, version_id = Secrets(config["license_vault_name"]).read_versioned(config["license_key_secret_name"])
    if license_key is None or not license_key.strip():
        raise RuntimeError("Brainstore license secret has no value; populate the application vault before applying infrastructure")
    # The version ID is public metadata. Never derive rollout metadata from the
    # key itself or copy it into Helm values, Terraform state or logs.
    if not version_id:
        raise RuntimeError("Brainstore license secret has no version ID")
    return license_key, version_id


def worker_revision(tls_rev, license_version_id):
    return hashlib.sha256(json.dumps([tls_rev, license_version_id]).encode()).hexdigest()


def run(mode, config, secrets=None, token_source=None):
    os.umask(0o077)
    if not re.fullmatch(r"[a-zA-Z0-9.-]+", config["hostname"]):
        raise RuntimeError("Invalid worker hostname")
    namespace = config["namespace"]
    secrets = secrets or Secrets(config["pki_vault_name"])
    token_source = token_source or Token()
    with tempfile.TemporaryDirectory() as path:
        directory = Path(path)
        server, ca_file = cluster_access(config, directory)
        kube = Kube(server, ca_file, token_source)
        binary = helm_binary(config, directory)

        def kubeconfig():
            return private_file(directory / "kubeconfig.json", json.dumps({
                "apiVersion": "v1", "kind": "Config", "current-context": "sandbox",
                "clusters": [{"name": "sandbox", "cluster": {"server": server, "certificate-authority": ca_file}}],
                "users": [{"name": "installer", "user": {"exec": {
                    "apiVersion": "client.authentication.k8s.io/v1",
                    "command": sys.executable,
                    "args": [str(Path(__file__).resolve()), "credential"],
                    "interactiveMode": "Never",
                }}}],
                "contexts": [{"name": "sandbox", "context": {"cluster": "sandbox", "user": "installer", "namespace": namespace}}],
            }))

        if mode == "delete":
            return uninstall(config, kube, binary, kubeconfig)

        # Fail before changing PKI or cluster secrets if onboarding is incomplete.
        license_key, license_version_id = read_license(config)
        log("Preparing TLS bundles in Key Vault")
        bundles = tls_bundles(secrets, config["tls_secrets"], config["hostname"])
        revision = tls_revision(bundles)

        log("Configuring namespace and credentials")
        # This also waits for the installer's Azure RBAC grant to propagate.
        if kube.request(f"/api/v1/namespaces/{namespace}", missing=True) is None:
            kube.request("/api/v1/namespaces", "POST", {"apiVersion": "v1", "kind": "Namespace", "metadata": {"name": namespace}})
        server_bundle, client_bundle = bundles["server"], bundles["client"]
        kube_upsert(kube, namespace, "sandbox-client-tls", {
            "client.pem": client_bundle["cert"], "client.key": client_bundle["key"], "server-ca.pem": client_bundle["ca_cert"]})
        kube_upsert(kube, namespace, "sandbox-tls", {
            "cert.pem": server_bundle["cert"], "key.pem": server_bundle["key"], "ca_cert.pem": server_bundle["ca_cert"]})
        kube_upsert(kube, namespace, "sandbox-telemetry", {"license-key": license_key})
        kube_upsert(kube, namespace, EXTERNAL_DNS_CONFIG_SECRET, {"azure.json": external_dns_config(config)})

        chart = directory / "sandbox-service.tgz"
        chart.write_bytes(download(config["chart_url"], chart_sha256(config["chart_url"])))
        values = private_file(directory / "values.json", json.dumps(release_values(config, worker_revision(revision, license_version_id))))
        renderer = directory / "post-render"
        renderer.write_text(f"#!/bin/sh\nexec {sys.executable} {Path(__file__).resolve()} post-render\n")
        renderer.chmod(0o700)
        log("Installing chart and waiting for readiness")
        result = helm(binary, kubeconfig(), "upgrade", "--install", RELEASE_NAME, str(chart), "--namespace", namespace,
                      "--values", values, "--post-renderer", str(renderer), "--wait", "--atomic",
                      "--timeout", f"{config['helm_timeout_seconds']}s", "--history-max", "5")
        if result.returncode:
            # Helm errors name the failed objects and API responses. They contain no chart values.
            print(result.stderr[-4000:], file=sys.stderr, flush=True)
            raise RuntimeError(f"Sandbox Service install failed (exit {result.returncode}); inspect worker rollout events")
        # OnDelete workers need a full readiness window after Helm succeeds.
        # A slow Helm upgrade must not consume their startup budget.
        worker_deadline = time.monotonic() + config["helm_timeout_seconds"]
        try:
            wait_for_workers(kube, namespace, config["helm_values"].get("replicas", 1), worker_deadline)
        except TimeoutError:
            raise RuntimeError(ROLLOUT_ERROR) from None
        log("Sandbox Service installed; TLS retained in Key Vault")
    return {"release": RELEASE_NAME, "namespace": namespace, "tls_revision": revision}


def main(argv):
    mode = argv[1] if len(argv) > 1 else "apply"
    if mode == "credential":
        # client-go consumes stdout. Never log the credential or save it to disk.
        json.dump(helm_credential(), sys.stdout)
        return 0
    config = json.loads(os.environ["SANDBOX_INSTALLER_CONFIG"])
    if mode == "post-render":
        import yaml

        documents = [document for document in yaml.safe_load_all(sys.stdin.read()) if document is not None]
        sys.stdout.write(yaml.safe_dump_all(post_render(documents, config), sort_keys=False))
        return 0
    if mode not in ("apply", "delete"):
        raise SystemExit(f"Unknown mode {mode}")
    output = run(mode, config)
    log(json.dumps(output))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))

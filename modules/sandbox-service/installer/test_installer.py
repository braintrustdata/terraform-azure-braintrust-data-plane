import json
import os
import sys
import subprocess
import unittest
from unittest import mock
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))

import installer  # noqa: E402

NAMES = {
    "seed": "seed", "server": "server", "client": "client",
    "client_cert": "client-cert", "client_key": "client-key", "server_ca": "server-ca",
}


class FakeSecrets:
    def __init__(self, values=None):
        self.values = dict(values or {})
        self.writes = []

    def read(self, name):
        value = self.values.get(name)
        return None if value in (None, installer.PLACEHOLDER) else value

    def read_versioned(self, name):
        return self.read(name), f"https://app.vault.azure.net/secrets/{name}/v1"

    def write(self, name, value):
        self.writes.append(name)
        self.values[name] = value


CONFIG = {
    "external_dns": {
        "client_id": "dns-client", "tenant_id": "tenant", "subscription_id": "sub", "resource_group": "rg",
    },
}


def chart_documents():
    return [
        {"kind": "StatefulSet", "metadata": {"name": "sandbox-service"}, "spec": {"template": {"spec": {
            "initContainers": [{"name": "node-prep", "command": ["/usr/local/bin/sandbox-service-node-init"]}],
            "containers": [{"name": "sandbox-service"}]}}}},
        {"kind": "Deployment", "metadata": {"name": "external-dns"}, "spec": {"template": {
            "metadata": {"labels": {"app": "external-dns"}},
            "spec": {"containers": [{"name": "external-dns"}]}}}},
        {"kind": "ServiceAccount", "metadata": {"name": "external-dns"}},
        {"kind": "Deployment", "metadata": {"name": "sandbox-worker-controller"}},
    ]


class TlsTest(unittest.TestCase):
    def test_first_run_creates_bundles_and_split_client_secrets(self):
        secrets = FakeSecrets({name: installer.PLACEHOLDER for name in NAMES.values()})
        bundles = installer.tls_bundles(secrets, NAMES, "nodes.example.sandbox.internal")
        self.assertEqual(secrets.values["client-cert"], bundles["client"]["cert"])
        self.assertEqual(secrets.values["client-key"], bundles["client"]["key"])
        self.assertEqual(secrets.values["server-ca"], bundles["client"]["ca_cert"])
        seed = json.loads(secrets.values["seed"])
        self.assertEqual(bundles["server"]["ca_cert"], seed["client"]["cert"])
        self.assertEqual(bundles["client"]["ca_cert"], seed["server"]["cert"])

    def test_rerun_keeps_bundles_and_writes_nothing(self):
        secrets = FakeSecrets()
        first = installer.tls_bundles(secrets, NAMES, "nodes.example.sandbox.internal")
        secrets.writes.clear()
        second = installer.tls_bundles(secrets, NAMES, "nodes.example.sandbox.internal")
        self.assertEqual(installer.tls_revision(first), installer.tls_revision(second))
        self.assertEqual(secrets.writes, [])

    def test_hostname_change_reissues_only_the_server_certificate(self):
        secrets = FakeSecrets()
        first = installer.tls_bundles(secrets, NAMES, "nodes.old.sandbox.internal")
        second = installer.tls_bundles(secrets, NAMES, "nodes.new.sandbox.internal")
        self.assertNotEqual(first["server"]["cert"], second["server"]["cert"])
        self.assertEqual(first["client"]["cert"], second["client"]["cert"])

    def test_refuses_to_rotate_trust_roots(self):
        secrets = FakeSecrets()
        installer.tls_bundles(secrets, NAMES, "nodes.example.sandbox.internal")
        secrets.values["seed"] = json.dumps({kind: installer.create_ca("other-" + kind) for kind in ("server", "client")})
        with self.assertRaisesRegex(RuntimeError, "trust roots differ"):
            installer.tls_bundles(secrets, NAMES, "nodes.example.sandbox.internal")


class PostRenderTest(unittest.TestCase):
    def test_adapts_node_prep_and_external_dns(self):
        documents = installer.post_render(chart_documents(), CONFIG)
        worker, dns, account = documents[0], documents[1], documents[2]
        prep = worker["spec"]["template"]["spec"]["initContainers"][0]
        self.assertEqual(prep["command"][:2], ["/bin/bash", "-c"])
        self.assertIn("NVMe Direct Disk", prep["command"][2])
        self.assertIn("exec /usr/local/bin/sandbox-service-node-init", prep["command"][2])
        template = dns["spec"]["template"]
        self.assertEqual(template["metadata"]["labels"][installer.WORKLOAD_IDENTITY_LABEL], "true")
        self.assertEqual(template["spec"]["volumes"][0]["secret"]["secretName"], installer.EXTERNAL_DNS_CONFIG_SECRET)
        self.assertEqual(template["spec"]["containers"][0]["volumeMounts"][0]["mountPath"], "/etc/kubernetes")
        self.assertEqual(account["metadata"]["annotations"][installer.WORKLOAD_IDENTITY_CLIENT_ID], "dns-client")

    def test_fails_when_node_prep_is_not_rendered(self):
        documents = chart_documents()
        documents[0]["spec"]["template"]["spec"].pop("initContainers")
        with self.assertRaisesRegex(RuntimeError, "node-prep"):
            installer.post_render(documents, CONFIG)

    def test_release_values_enable_node_prep(self):
        values = installer.release_values({"helm_values": {"replicas": 1}}, "rev")
        self.assertEqual(values["nodePrep"], {"enabled": True})
        self.assertEqual(values["tlsRevision"], "rev")

    def test_external_dns_config_uses_workload_identity(self):
        config = json.loads(installer.external_dns_config(CONFIG))
        self.assertTrue(config["useWorkloadIdentityExtension"])
        self.assertEqual(config["aadClientId"], "dns-client")
        self.assertNotIn("aadClientSecret", config)


class ChartTest(unittest.TestCase):
    def test_chart_digest_is_required(self):
        digest = "a" * 64
        self.assertEqual(installer.chart_sha256(f"https://bucket.s3.amazonaws.com/sandbox-service/{digest}/sandbox-service-0.1.0.tgz"), digest)
        with self.assertRaises(RuntimeError):
            installer.chart_sha256("https://bucket.s3.amazonaws.com/sandbox-service/latest/sandbox-service.tgz")


class TokenTest(unittest.TestCase):
    def test_token_is_cached_until_near_expiry(self):
        calls = []

        def fetch():
            calls.append(1)
            return {"accessToken": f"t{len(calls)}", "expires_on": 4102444800}

        token = installer.Token(fetch)
        self.assertEqual(token(), "t1")
        self.assertEqual(token(), "t1")
        self.assertEqual(len(calls), 1)


class FakeKube:
    """Serves the worker controller and StatefulSet; records writes."""

    def __init__(self, controller=True, busy=0):
        self.puts = []
        self.busy = busy
        self.controller = {"spec": {"template": {"spec": {"containers": [
            {"name": installer.CONTROLLER_CONTAINER, "args": ["--replicas=3", "--namespace=x"]},
        ]}}}} if controller else None

    def request(self, path, method="GET", body=None, missing=False, content_type=None):
        if path.endswith(f"/deployments/{installer.CONTROLLER_DEPLOYMENT}"):
            if method == "PUT":
                self.puts.append(body)
                return body
            return self.controller
        if path.endswith(f"/statefulsets/{installer.WORKER_STATEFULSET}"):
            return {"metadata": {"generation": 2}, "spec": {"replicas": self.busy},
                    "status": {"observedGeneration": 2, "replicas": self.busy,
                               "updatedReplicas": self.busy, "readyReplicas": self.busy}}
        raise AssertionError(path)


def completed(returncode=0, stderr=""):
    return subprocess.CompletedProcess([], returncode, "", stderr)


class UninstallTest(unittest.TestCase):
    config = {"namespace": "sandbox-service", "helm_timeout_seconds": 0}

    def uninstall(self, kube, *helm_results):
        calls = []

        def helm(binary, kubeconfig, *args):
            calls.append(args[0])
            return helm_results[len(calls) - 1]

        with mock.patch.object(installer, "helm", helm), mock.patch.object(installer.time, "sleep"):
            result = installer.uninstall(self.config, kube, "helm", lambda: "kubeconfig")
        return result, calls

    def test_drain_sets_the_controller_target_to_zero(self):
        kube = FakeKube()
        self.assertTrue(installer.request_drain(kube, "ns"))
        self.assertEqual(kube.puts[0]["spec"]["template"]["spec"]["containers"][0]["args"], ["--replicas=0", "--namespace=x"])

    def test_missing_release_is_safe_to_retry(self):
        kube = FakeKube()
        result, calls = self.uninstall(kube, completed(1, "Error: release: not found"))
        self.assertEqual((result, calls, kube.puts), ({}, ["status"], []))

    def test_busy_workers_block_uninstall(self):
        with self.assertRaisesRegex(RuntimeError, "drain"):
            self.uninstall(FakeKube(busy=2), completed())

    def test_refused_pre_delete_hook_blocks_uninstall(self):
        with self.assertRaisesRegex(RuntimeError, "drain"):
            self.uninstall(FakeKube(), completed(), completed(1, 'pre-delete hook "check-drained" failed'))

    def test_drained_workers_are_uninstalled(self):
        result, calls = self.uninstall(FakeKube(), completed(), completed())
        self.assertEqual(calls, ["status", "uninstall"])
        self.assertTrue(result["uninstalled"])

    def test_missing_controller_skips_the_drain_wait(self):
        result, calls = self.uninstall(FakeKube(controller=False, busy=2), completed(), completed())
        self.assertEqual(calls, ["status", "uninstall"])


class InstallReadinessTest(unittest.TestCase):
    def setUp(self):
        self.now = 0
        self.ready_at = 49
        self.helm_result = completed()
        self.kube = mock.Mock()
        self.kube.request.side_effect = self.request
        self.config = {
            **CONFIG, "namespace": "sandbox-service",
            "hostname": "nodes.example.sandbox.internal",
            "pki_vault_name": "sandbox-pki",
            "tls_secrets": NAMES, "helm_timeout_seconds": 40,
            "helm_values": {"replicas": 1},
            "chart_url": "https://bucket.s3.amazonaws.com/sandbox-service/" + "a" * 64 + "/sandbox-service-0.1.0.tgz",
        }

    def request(self, path, *args, **kwargs):
        if "/statefulsets/" not in path:
            return {}
        ready = int(self.ready_at is not None and self.now >= self.ready_at)
        return {
            "metadata": {"generation": 1}, "spec": {"replicas": 1},
            "status": {"observedGeneration": 1, "replicas": 1,
                       "updatedReplicas": 1, "readyReplicas": ready},
        }

    def sleep(self, seconds):
        self.now += seconds
        if self.now > 200:
            raise AssertionError("Worker readiness must have a bounded timeout")

    def helm(self, *args):
        self.rendered_values = json.loads(Path(args[args.index("--values") + 1]).read_text())
        self.now += 39  # Almost the entire Helm timeout.
        return self.helm_result

    def run_installer(self):
        bundles = {
            kind: {"cert": kind + "-cert", "key": kind + "-key", "ca_cert": "ca"}
            for kind in ("server", "client")
        }
        with mock.patch.multiple(
            installer,
            cluster_access=mock.Mock(return_value=("https://sandbox", "ca.pem")),
            Kube=mock.Mock(return_value=self.kube),
            helm_binary=mock.Mock(return_value="helm"),
            tls_bundles=mock.Mock(return_value=bundles),
            read_license=mock.Mock(return_value=("synthetic-license", "https://app.vault.azure.net/secrets/license/v1")),
            kube_upsert=mock.Mock(), download=mock.Mock(return_value=b"chart"),
            helm=mock.Mock(side_effect=self.helm),
        ), mock.patch.object(installer.time, "monotonic", side_effect=lambda: self.now), \
                mock.patch.object(installer.time, "sleep", side_effect=self.sleep):
            return installer.run("apply", self.config, secrets=FakeSecrets(), token_source=lambda: "token")

    def test_slow_helm_leaves_full_time_for_worker_startup(self):
        result = self.run_installer()
        self.assertEqual(result["release"], installer.RELEASE_NAME)
        self.assertEqual(self.now, 49)
        rendered = json.dumps(self.rendered_values)
        self.assertNotIn("synthetic-license", rendered)
        self.assertNotIn("license-key", rendered)
        bundles = {kind: {"cert": kind + "-cert"} for kind in ("server", "client")}
        tls = installer.tls_revision(bundles)
        self.assertEqual(result["tls_revision"], tls)
        self.assertEqual(self.rendered_values["tlsRevision"], installer.worker_revision(tls, "https://app.vault.azure.net/secrets/license/v1"))

    def test_missing_license_stops_before_mutating_pki_or_cluster_secrets(self):
        with mock.patch.object(installer, "cluster_access", return_value=("https://sandbox", "ca.pem")), \
                mock.patch.object(installer, "Kube"), \
                mock.patch.object(installer, "helm_binary", return_value="helm"), \
                mock.patch.object(installer, "read_license", side_effect=RuntimeError("license secret has no value")), \
                mock.patch.object(installer, "tls_bundles") as tls, \
                mock.patch.object(installer, "kube_upsert") as upsert, \
                mock.patch.object(installer, "helm") as helm:
            with self.assertRaisesRegex(RuntimeError, "license secret has no value"):
                installer.run("apply", self.config, secrets=FakeSecrets(), token_source=lambda: "token")
            tls.assert_not_called()
            upsert.assert_not_called()
            helm.assert_not_called()

    def test_unready_workers_exhaust_their_own_timeout(self):
        self.ready_at = None
        with self.assertRaisesRegex(RuntimeError, "workers are not ready"):
            self.run_installer()
        self.assertEqual(self.now, 79)

    def test_failed_helm_does_not_wait_for_workers(self):
        self.helm_result = completed(1, "helm failed")
        with self.assertRaisesRegex(RuntimeError, "install failed"):
            self.run_installer()
        self.assertFalse(any("/statefulsets/" in call.args[0] for call in self.kube.request.call_args_list))


class SecretsTest(unittest.TestCase):
    def test_waits_for_key_vault_role_assignments(self):
        results = [completed(1, "(Forbidden) Caller is not authorized"), subprocess.CompletedProcess([], 0, '{"value": "v"}', "")]
        with mock.patch.object(installer.subprocess, "run", side_effect=results) as run, \
                mock.patch.object(installer.time, "sleep"):
            self.assertEqual(installer.Secrets("vault").read("name"), "v")
        self.assertEqual(run.call_count, 2)

    def test_missing_secret_is_absent_without_retrying(self):
        with mock.patch.object(installer.subprocess, "run", return_value=completed(1, "(SecretNotFound) not found")) as run:
            self.assertIsNone(installer.Secrets("vault").read("name"))
        self.assertEqual(run.call_count, 1)


class LoginTest(unittest.TestCase):
    def setUp(self):
        self.token_file = Path(self.enterContext(__import__("tempfile").TemporaryDirectory())) / "token"
        self.token_file.write_text("federated-token\n")
        self.environ = {"AZURE_FEDERATED_TOKEN_FILE": str(self.token_file), "AZURE_CLIENT_ID": "client", "AZURE_TENANT_ID": "tenant"}
        self.now = [0.0]

    def login(self, results):
        commands = []

        def runner(command):
            commands.append(command)
            return results.pop(0)

        def sleep(seconds):
            self.now[0] += seconds

        return installer.Login(self.environ, runner, lambda: self.now[0], sleep), commands

    def test_signs_in_with_the_federated_token_once_until_refresh(self):
        login, commands = self.login([completed(0), completed(0)])
        login()
        login()
        self.assertEqual(len(commands), 1)
        self.assertIn("federated-token", commands[0])
        self.assertEqual(commands[0][commands[0].index("--username") + 1], "client")
        self.now[0] += installer.Login.refresh_seconds
        login()
        self.assertEqual(len(commands), 2)

    def test_waits_for_a_new_federated_credential(self):
        login, commands = self.login([completed(1, "AADSTS70021: No matching federated identity record"), completed(0)])
        login()
        self.assertEqual(len(commands), 2)

    def test_gives_up_after_the_wait(self):
        login, _ = self.login([completed(1, "AADSTS70021")] * 100)
        with self.assertRaisesRegex(RuntimeError, "AADSTS70021"):
            login()

    def test_outside_a_pod_uses_the_existing_sign_in(self):
        login, commands = self.login([])
        login.environ = {}
        login()
        self.assertEqual(commands, [])


class LicenseTest(unittest.TestCase):
    def test_no_license_fallback_to_pki(self):
        config = {"license_vault_name": "app", "pki_vault_name": "pki", "license_key_secret_name": "license"}
        vaults = {"app": FakeSecrets(), "pki": FakeSecrets({"license": "wrong-vault"})}
        with mock.patch.object(installer, "Secrets", side_effect=vaults.__getitem__):
            with self.assertRaisesRegex(RuntimeError, "license secret has no value"):
                installer.read_license(config)
            vaults["app"].write("license", "valid")
            self.assertEqual(installer.read_license(config), ("valid", "https://app.vault.azure.net/secrets/license/v1"))

    def test_empty_and_placeholder_license_fail_before_install(self):
        config = {"license_vault_name": "app", "license_key_secret_name": "license"}
        for value in (None, "", "   ", installer.PLACEHOLDER):
            with self.subTest(value=value), mock.patch.object(installer, "Secrets", return_value=FakeSecrets({"license": value})):
                with self.assertRaisesRegex(RuntimeError, "license secret has no value"):
                    installer.read_license(config)

    def test_missing_version_metadata_is_rejected(self):
        with mock.patch.object(installer, "Secrets") as secrets:
            secrets.return_value.read_versioned.return_value = ("synthetic-license", None)
            with self.assertRaisesRegex(RuntimeError, "no version ID"):
                installer.read_license({"license_vault_name": "app", "license_key_secret_name": "license"})

    def test_worker_revision_changes_for_license_version_and_keeps_tls_revision(self):
        first = installer.worker_revision("tls", "https://app.vault.azure.net/secrets/license/v1")
        self.assertEqual(first, installer.worker_revision("tls", "https://app.vault.azure.net/secrets/license/v1"))
        self.assertNotEqual(first, installer.worker_revision("tls", "https://app.vault.azure.net/secrets/license/v2"))
        self.assertNotEqual(first, installer.worker_revision("new-tls", "https://app.vault.azure.net/secrets/license/v1"))


class ClusterAccessTest(unittest.TestCase):
    def test_helm_can_renew_during_rollback(self):
        with mock.patch.object(installer, "az", side_effect=[
            {"accessToken": "initial", "expires_on": 2000000000},
            {"accessToken": "renewed", "expires_on": 2000003600},
        ]):
            first = installer.helm_credential()
            second = installer.helm_credential()
        self.assertEqual(first["status"]["token"], "initial")
        self.assertEqual(second["status"]["token"], "renewed")
        expiry = installer.datetime.datetime.fromisoformat(first["status"]["expirationTimestamp"])
        self.assertEqual(expiry.timestamp(), 2000000000 - 300)

    def test_uses_the_configured_server_and_ca(self):
        with __import__("tempfile").TemporaryDirectory() as path:
            server, ca_file = installer.cluster_access(
                {"kubernetes": {"server": "https://kubernetes.default.svc", "ca": "PEM"}}, Path(path))
            self.assertEqual(server, "https://kubernetes.default.svc")
            self.assertEqual(Path(ca_file).read_text(), "PEM")
            self.assertEqual(os.stat(ca_file).st_mode & 0o777, 0o600)


if __name__ == "__main__":
    unittest.main()

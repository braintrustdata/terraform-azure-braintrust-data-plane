#!/usr/bin/env python3
"""Validate the Azure Terraform/Helm contract without contacting Kubernetes."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import tempfile
from render_values import build_values

BASE = Path(__file__).resolve().parent


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--chart", required=True, help="Path to the unpacked Braintrust Helm chart")
    parser.add_argument("--outputs", type=Path, default=BASE / "fixtures/terraform-output.json")
    parser.add_argument("--org-name")
    parser.add_argument("--core-only", action="store_true", help="Check the first checkpoint with Gateway disabled")
    parser.add_argument("--key-vault-name")
    args = parser.parse_args()
    values = build_values(json.loads(args.outputs.read_text()), args.org_name, args.key_vault_name)
    if args.core_only:
        values["aiGateway"] = {"enabled": False, "useGateway": False}
    env = os.environ.copy()
    with tempfile.TemporaryDirectory(prefix="azure-helm-contract-") as tmp:
        overlay = Path(tmp) / "generated-values.json"
        overlay.write_text(json.dumps(values))
        options = ["-f", str(BASE / "values.yaml"), "-f", str(overlay)]
        lint = subprocess.run(["helm", "lint", args.chart, "--strict", *options], env=env, capture_output=True, text=True)
        if lint.returncode:
            raise SystemExit(lint.stdout + lint.stderr)
        rendered = subprocess.run(["helm", "template", "braintrust", args.chart, "--namespace", "braintrust", *options], env=env, capture_output=True, text=True, check=True).stdout
        parsed = subprocess.run(["yq", "eval-all", "-o=json", "-I=0", "[.]", "-"], input=rendered, capture_output=True, text=True, check=True).stdout
    documents = [item for item in json.loads(parsed) if item]
    objects = {(item["kind"], item["metadata"]["name"]): item for item in documents}
    checks = []

    def check(condition, description):
        if not condition:
            raise SystemExit("Azure contract failed: " + description)
        checks.append(description)

    def obj(kind, name):
        check((kind, name) in objects, f"{kind} {name} exists")
        return objects[(kind, name)]

    client = values["azure"]["keyVaultCSIclientID"]
    for name in ["braintrust-api", "brainstore"]:
        account = obj("ServiceAccount", name)
        check(account["metadata"]["annotations"]["azure.workload.identity/client-id"] == client, name + " client ID matches Terraform")
    provider = obj("SecretProviderClass", values["azure"]["keyVaultName"])
    params = provider["spec"]["parameters"]
    check(params["clientID"] == client and params["tenantId"] == values["azure"]["tenantId"], "CSI uses the Terraform workload identity and tenant")
    secret_keys = {entry["key"] for secret in provider["spec"]["secretObjects"] for entry in secret["data"]}
    check({"PG_URL", "REDIS_URL", "BRAINSTORE_LICENSE_KEY", "FUNCTION_SECRET_KEY", "AZURE_STORAGE_CONNECTION_STRING"} <= secret_keys, "Key Vault sync covers application secret keys")
    storage = obj("StorageClass", "local")
    check(storage["provisioner"] == "localdisk.csi.acstor.io", "StorageClass matches Azure Container Storage v2")
    check(storage["volumeBindingMode"] == "WaitForFirstConsumer", "cache volume binding follows pod placement")
    for role in ["reader", "fastreader", "writer"]:
        name = "brainstore-" + role
        deployment = obj("Deployment", name)
        template = deployment["spec"]["template"]
        spec = template["spec"]
        check(spec["serviceAccountName"] == "brainstore" and template["metadata"]["labels"]["azure.workload.identity/use"] == "true", name + " uses workload identity")
        check(spec["nodeSelector"]["kubernetes.azure.com/agentpool"] == "brainstore", name + " selects the Terraform Brainstore pool")
        volumes = {volume["name"]: volume for volume in spec["volumes"]}
        claim = volumes["cache-volume"]["ephemeral"]["volumeClaimTemplate"]["spec"]
        check(claim["storageClassName"] == "local" and claim["resources"]["requests"]["storage"] == "64Gi", name + " requests an explicit local cache volume")
        check(volumes["secrets-store-inline"]["csi"]["volumeAttributes"]["secretProviderClass"] == values["azure"]["keyVaultName"], name + " mounts the selected vault")
        config = obj("ConfigMap", name)["data"]
        check(config["BRAINSTORE_OBJECT_STORE_CACHE_FILE_SIZE"] == "32Gi", name + " cache file budget fits its volume")
    if not args.core_only:
        gateway = obj("Deployment", "braintrust-ai-gateway")["spec"]["template"]["spec"]
        gateway_env = {entry["name"]: entry for entry in gateway["containers"][0]["env"]}
        for name in ["COMPLETIONS_CACHE_REDIS_URL", "AUTH_CACHE_REDIS_URL"]:
            ref = gateway_env[name]["valueFrom"]["secretKeyRef"]
            check(ref == {"name": "braintrust-secrets", "key": "REDIS_URL"}, name + " uses the Terraform-backed Redis URL")
        check(gateway["nodeSelector"]["kubernetes.azure.com/agentpool"] == "services", "Gateway selects the Terraform services pool")
    else:
        check(("Deployment", "braintrust-ai-gateway") not in objects, "Gateway is absent from the core checkpoint")
    api = obj("Deployment", "braintrust-api")["spec"]["template"]
    check(api["metadata"]["labels"]["azure.workload.identity/use"] == "true", "API workload identity label is enabled")
    jobs = [item for item in documents if item["kind"] == "Job"]
    check(bool(jobs), "migration Job is rendered")
    for job in jobs:
        spec = job["spec"]["template"]["spec"]
        check(spec["serviceAccountName"] == "braintrust-api", "migration Job uses the federated API service account")
        check(any(v.get("csi", {}).get("volumeAttributes", {}).get("secretProviderClass") == values["azure"]["keyVaultName"] for v in spec.get("volumes", [])), "migration Job can mount Key Vault before app startup")
    check(all(item["spec"].get("type", "ClusterIP") == "ClusterIP" for item in documents if item["kind"] == "Service"), "application reference does not provision ingress")
    check(not any(item["kind"] == "Deployment" and "loop-runtime" in item["metadata"]["name"] for item in documents), "Loop remains disabled")
    check(all(item["metadata"].get("namespace", "braintrust") == "braintrust" for item in documents), "namespaces match Terraform federation subjects")
    print(json.dumps({"status": "passed", "profile": "core" if args.core_only else "core-and-gateway", "checks": len(checks), "objects": len(documents), "chart": args.chart}, indent=2))


if __name__ == "__main__":
    main()

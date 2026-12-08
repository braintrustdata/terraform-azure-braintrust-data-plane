"""Sandbox Service installer for AKS.

Runs as a Container Apps job inside the VNet, so it can reach the private
cluster API. Port of terraform-aws-braintrust-data-plane
modules/sandbox-service/installer/installer.py (and the GKE bootstrap.py).

Configuration comes from SANDBOX_INSTALLER_CONFIG (JSON, see
bootstrap.tf local.installer_config). SANDBOX_INSTALLER_MODE is "apply" or
"delete". Authentication uses the job's managed identity (AZURE_CLIENT_ID).

TODO: implement. Steps, mirroring the AWS installer:

apply:
  1. TLS: if the Key Vault seed/server/client secrets still hold
     "pending-installer", generate persistent CAs and server/client mTLS
     bundles for config["hostname"] and write them to Key Vault. Never print
     key material.
  2. Get cluster credentials with Entra ID (az aks get-credentials +
     kubelogin convert-kubeconfig -l msi).
  3. Download Helm from config["helm"]["url"], verify helm.sha256.
  4. Download config["chart_url"], verify the SHA-256 embedded in its path.
  5. Write Kubernetes Secrets in config["namespace"]: server TLS bundle and
     "sandbox-telemetry" (license-key read from license_key_secret_id).
  6. helm upgrade --install with config["helm_values"], --wait, timeout
     helm_timeout_seconds. The values pin workerNodeSelector to the current
     pool so the controller drains a replaced pool.
  7. Exit non-zero on failure so the job execution reports Failed.

delete:
  1. Set the chart's worker replicas to zero to request a drain, wait for
     the worker controller (see the sandbox-rollout ConfigMap).
  2. helm uninstall; the chart's check-drained pre-delete hook refuses while
     workers remain occupied, which must fail the execution.
"""

import json
import os
import sys


def main() -> int:
    mode = os.environ.get("SANDBOX_INSTALLER_MODE", "apply")
    config = json.loads(os.environ["SANDBOX_INSTALLER_CONFIG"])
    print(f"sandbox installer: mode={mode} cluster={config['cluster_name']}")
    print("sandbox installer: not implemented yet", file=sys.stderr)
    return 1


if __name__ == "__main__":
    sys.exit(main())

#!/usr/bin/env python3
"""Render a temporary Pod/ConfigMap that tests the application's Azure identity."""
import argparse
import json
from pathlib import Path
import re
import sys
sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from render_values import build_values

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--org-name")
parser.add_argument("--key-vault-name")
parser.add_argument("--name", default="azure-reference-probe")
args = parser.parse_args()
if not re.fullmatch(r"[a-z0-9]([-a-z0-9]{0,50}[a-z0-9])?", args.name):
    parser.error("Use a short lowercase Kubernetes resource name")
values = build_values(json.load(sys.stdin), args.org_name, args.key_vault_name)
meta = {"name": args.name, "namespace": "braintrust", "labels": {"app.kubernetes.io/component": "azure-reference-probe"}}
config = {"apiVersion": "v1", "kind": "ConfigMap", "metadata": meta,
          "data": {"probe.py": Path(__file__).with_name("runtime_probe.py").read_text()}}
pod = {"apiVersion": "v1", "kind": "Pod", "metadata": {**meta, "labels": {**meta["labels"], "azure.workload.identity/use": "true"}},
       "spec": {"restartPolicy": "Never", "serviceAccountName": "braintrust-api",
                "nodeSelector": {"kubernetes.azure.com/agentpool": "services"},
                "containers": [{"name": "probe", "image": "python:3.13-alpine@sha256:79e7a9b9ff1cbceff819f856fb374477792a5967759d94df266de7b7b4120e6f",
                    "command": ["python", "/checks/probe.py"],
                    "env": [{"name": "AZURE_STORAGE_ACCOUNT_NAME", "value": values["objectStorage"]["azure"]["storageAccountName"]}],
                    "resources": {"requests": {"cpu": "100m", "memory": "128Mi"}, "limits": {"cpu": "500m", "memory": "256Mi"}},
                    "volumeMounts": [{"name": "checks", "mountPath": "/checks", "readOnly": True}, {"name": "secrets-store-inline", "mountPath": "/mnt/secrets-store", "readOnly": True}]}],
                "volumes": [{"name": "checks", "configMap": {"name": args.name}}, {"name": "secrets-store-inline", "csi": {"driver": "secrets-store.csi.k8s.io", "readOnly": True, "volumeAttributes": {"secretProviderClass": values["azure"]["keyVaultName"]}}}]}}
json.dump({"apiVersion": "v1", "kind": "List", "items": [config, pod]}, sys.stdout, indent=2)
sys.stdout.write("\n")

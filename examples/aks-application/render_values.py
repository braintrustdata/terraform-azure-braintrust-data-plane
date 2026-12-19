#!/usr/bin/env python3
"""Project non-secret Terraform outputs into the Azure Helm values contract."""
import argparse
import json
import re
import sys
import uuid


def output_value(outputs, name, default=None):
    value = outputs.get(name, default)
    if isinstance(value, dict) and "value" in value:
        if value.get("sensitive", False):
            raise ValueError(f"{name} must be a non-sensitive output")
        return value["value"]
    return value


def required_string(value, name):
    if not isinstance(value, str) or not value.strip():
        raise ValueError(f"{name} must be a non-empty string")
    return value.strip()


def build_values(outputs, org_name=None, key_vault_name=None):
    if not isinstance(outputs, dict):
        raise ValueError("Expected the JSON object from terraform output -json")
    org = required_string(org_name or output_value(outputs, "braintrust_org_name"), "org name")
    if org == "*":
        raise ValueError("This reference configuration requires one organization name")
    client = str(uuid.UUID(required_string(output_value(outputs, "workload_identity_client_id"), "workload identity client ID")))
    tenant = str(uuid.UUID(required_string(output_value(outputs, "azure_tenant_id"), "tenant ID")))
    vault = required_string(key_vault_name or output_value(outputs, "key_vault_name"), "Key Vault name (use --key-vault-name for an existing vault)")
    if not re.fullmatch(r"[A-Za-z][A-Za-z0-9-]{1,22}[A-Za-z0-9]", vault):
        raise ValueError("Key Vault name must be 3-24 letters, digits, or hyphens")
    storage = output_value(outputs, "helm_object_storage_values")
    if storage is None:
        storage = {"storageAccountName": output_value(outputs, "storage_account_name"),
                   "brainstoreContainer": "brainstore", "responseContainer": "responses", "codeBundleContainer": "code-bundles"}
    if not isinstance(storage, dict):
        raise ValueError("helm_object_storage_values must be an object")
    storage = {name: required_string(storage.get(name), name) for name in
               ["storageAccountName", "brainstoreContainer", "responseContainer", "codeBundleContainer"]}
    if not re.fullmatch(r"[a-z0-9]{3,24}", storage["storageAccountName"]):
        raise ValueError("Storage account name must be 3-24 lowercase letters or digits")
    return {"cloud": "azure", "global": {"orgName": org, "namespace": "braintrust"},
            "azure": {"tenantId": tenant, "keyVaultCSIclientID": client, "keyVaultName": vault},
            "api": {"serviceAccount": {"azureClientId": client}},
            "brainstore": {"serviceAccount": {"azureClientId": client}},
            "objectStorage": {"azure": storage}}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--org-name", help="Braintrust organization name; otherwise use the Terraform output")
    parser.add_argument("--key-vault-name", help="Explicit name when using an existing Key Vault")
    args = parser.parse_args()
    try:
        values = build_values(json.load(sys.stdin), args.org_name, args.key_vault_name)
    except (ValueError, TypeError, KeyError) as error:
        parser.exit(2, f"Cannot render Azure values: {error}\n")
    json.dump(values, sys.stdout, indent=2)
    sys.stdout.write("\n")


if __name__ == "__main__":
    main()

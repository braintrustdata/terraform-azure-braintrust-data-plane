"""Render actual mocked Terraform outputs into pinned Helm charts, without Azure."""

import argparse
import copy
import json
from pathlib import Path
import subprocess
import tempfile

import yaml


def check(contract, chart, create_namespace, loop_enabled):
    identity = contract["identity"]
    namespace = identity["namespace"]
    accounts = identity["service_accounts"]
    vault = contract["vault"]
    keys = {
        "redis_connection_string": "REDIS_URL",
        "postgres_connection_string": "PG_URL",
        "brainstore_license_key": "BRAINSTORE_LICENSE_KEY",
        "function_key": "FUNCTION_SECRET_KEY",
        "storage_connection_string": "AZURE_STORAGE_CONNECTION_STRING",
    }
    values = {
        "cloud": "azure",
        "global": {"createNamespace": create_namespace, "namespace": namespace},
        "azure": {
            "tenantId": contract["tenant_id"],
            "keyVaultName": vault["name"],
            "keyVaultCSIclientID": contract["application_client_id"],
        },
        "api": {
            "serviceAccount": {
                "name": accounts["api"],
                "azureClientId": contract["application_client_id"],
            },
            "nodeSelector": contract["placement"]["services"],
        },
        "brainstore": {
            "serviceAccount": {
                "name": accounts["brainstore"],
                "azureClientId": contract["application_client_id"],
            }
        },
        "objectStorage": {"azure": contract["storage"]},
        "azureKeyVaultDriver": {
            "secrets": [
                {
                    "keyVaultSecretName": vault["secret_names"][key],
                    "keyVaultSecretType": "secret",
                    "kubernetesSecretKey": env,
                }
                for key, env in keys.items()
            ]
        },
        "aiGateway": {
            "enabled": True,
            "nodeSelector": contract["placement"]["services"],
        },
    }
    for role in ["reader", "writer", "fastreader", "automationwriter"]:
        values["brainstore"][role] = {
            "nodeSelector": contract["placement"]["brainstore"]
        }
    values.update(copy.deepcopy(contract["loop"] or {"loopRuntime": {}}))
    values["loopRuntime"]["enabled"] = loop_enabled
    values["loopRuntime"]["nodeSelector"] = contract["placement"]["services"]
    with tempfile.TemporaryDirectory() as directory:
        path = Path(directory) / "values.json"
        path.write_text(json.dumps(values))
        manifests = subprocess.check_output(
            [
                "helm",
                "template",
                "readiness",
                str(chart),
                "--namespace",
                namespace,
                "-f",
                str(chart / "ci/values-azure.yaml"),
                "-f",
                str(path),
            ],
            text=True,
        )
    docs = [d for d in yaml.safe_load_all(manifests) if d]
    names = {d["metadata"]["name"]: d for d in docs if d["kind"] == "ServiceAccount"}
    for role in ["api", "brainstore"] + (["loop_runtime"] if loop_enabled else []):
        account = names[accounts[role]]
        assert account["metadata"]["namespace"] == namespace
        client = (
            contract["loop"]["loopRuntime"]["serviceAccount"]["azureClientId"]
            if role == "loop_runtime"
            else contract["application_client_id"]
        )
        assert (
            account["metadata"]["annotations"]["azure.workload.identity/client-id"]
            == client
        )
    if not loop_enabled:
        assert accounts["loop_runtime"] not in names
    csi = [d for d in docs if d["kind"] == "SecretProviderClass"]
    application = next(
        d for d in csi if d["spec"]["parameters"]["keyvaultName"] == vault["name"]
    )
    assert (
        application["spec"]["parameters"]["clientID"]
        == contract["application_client_id"]
    )
    objects = yaml.safe_load(application["spec"]["parameters"]["objects"])["array"]
    assert {yaml.safe_load(s)["objectName"] for s in objects} == set(
        vault["secret_names"].values()
    )
    assert len(csi) == (2 if loop_enabled else 1)
    for deployment in [d for d in docs if d["kind"] == "Deployment"]:
        pod = deployment["spec"]["template"]["spec"]
        assert deployment["metadata"]["namespace"] == namespace
        assert pod["serviceAccountName"] in names
        if pod["serviceAccountName"] in [accounts["api"], accounts["loop_runtime"]]:
            assert pod["nodeSelector"] == contract["placement"]["services"]
        elif pod["serviceAccountName"] == accounts["brainstore"]:
            assert pod["nodeSelector"] == contract["placement"]["brainstore"]
    if loop_enabled:
        tls = next(d for d in csi if d != application)
        expected = contract["loop"]["loopRuntime"]["sandbox"]["azureKeyVaultTls"]
        assert (
            tls["spec"]["parameters"]["keyvaultName"]
            == expected["keyVaultName"]
            != vault["name"]
        )
    print(
        f"PASS {chart}: namespace={namespace}, createNamespace={create_namespace}, loop={loop_enabled}"
    )


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--events", type=Path, required=True)
    parser.add_argument("--chart", type=Path, required=True)
    parser.add_argument(
        "--azure-loop",
        action="store_true",
        help="Exercise Azure Loop using the unmerged companion chart",
    )
    args = parser.parse_args()
    events = [json.loads(line) for line in args.events.read_text().splitlines()]
    assert any(e.get("test_summary", {}).get("status") == "pass" for e in events), (
        "Terraform tests did not pass"
    )
    for run in [
        "application_handoff",
        "application_handoff_custom_names",
        "application_handoff_without_loop",
    ]:
        event = next(
            e
            for e in events
            if e.get("type") == "test_state" and e.get("@testrun") == run
        )
        output = event["test_state"]["outputs"]["application_contract"]
        assert not output["sensitive"]
        has_overlay = output["value"]["loop"] is not None
        assert has_overlay == (run != "application_handoff_without_loop")
        loop_modes = [False, True] if args.azure_loop and has_overlay else [False]
        for create_namespace in [False, True]:
            for loop in loop_modes:
                check(output["value"], args.chart, create_namespace, loop)


if __name__ == "__main__":
    main()

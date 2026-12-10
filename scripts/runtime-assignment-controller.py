#!/usr/bin/env python3
"""Sandbox proof of a separate Azure runtime-role assignment authority.

The trusted caller supplies config and a fresh AWS assertion. Deployment must
never receive the controller assertion, token, or execution environment.
"""

import argparse
import datetime as dt
import json
import re
import urllib.error
import urllib.parse
import urllib.request
import uuid
from pathlib import Path

ARM = "https://management.azure.com"
ROLE_API = "2022-04-01"
POLICY_API = "2022-06-01"
POLICY_DEFINITION_API = "2023-04-01"
EXEMPTION_API = "2022-07-01-preview"
IDENTITY_API = "2023-01-31"


def fail(message):
    raise RuntimeError(message)


def read_json(path):
    return json.loads(Path(path).read_text())


def record(path, name, **details):
    item = {"at": dt.datetime.now(dt.timezone.utc).isoformat(), "name": name, **details}
    with Path(path).open("a") as stream:
        stream.write(json.dumps(item, sort_keys=True) + "\n")
        stream.flush()


def request(method, url, token, journal, name, body=None):
    headers = {"Authorization": "Bearer " + token, "User-Agent": "Braintrust-Azure-BYOC-IAM-Controller-Probe"}
    payload = None
    if body is not None:
        headers["Content-Type"] = "application/json"
        payload = json.dumps(body).encode()
    req = urllib.request.Request(url, data=payload, headers=headers, method=method)
    try:
        response = urllib.request.urlopen(req, timeout=45)
    except urllib.error.HTTPError as error:
        response = error
    raw = response.read().decode(errors="replace")
    try:
        value = json.loads(raw) if raw else {}
    except json.JSONDecodeError:
        value = {}
    record(journal, name, method=method, status=response.status,
           request_id=response.headers.get("x-ms-request-id"),
           error=value.get("error", {}).get("code") if isinstance(value, dict) else None)
    return response.status, value


def arm(method, resource, api, token, journal, name, body=None, query=None):
    params = {"api-version": api, **(query or {})}
    url = ARM + resource + "?" + urllib.parse.urlencode(params)
    return request(method, url, token, journal, name, body)


def exchange(config, assertion):
    form = urllib.parse.urlencode({
        "client_id": config["controller_client_id"],
        "grant_type": "client_credentials",
        "scope": "https://management.azure.com/.default",
        "client_assertion_type": "urn:ietf:params:oauth:client-assertion-type:jwt-bearer",
        "client_assertion": assertion,
    }).encode()
    req = urllib.request.Request(
        f"https://login.microsoftonline.com/{config['tenant_id']}/oauth2/v2.0/token",
        data=form, headers={"Content-Type": "application/x-www-form-urlencoded"}, method="POST")
    try:
        with urllib.request.urlopen(req, timeout=45) as response:
            data = json.load(response)
    except urllib.error.HTTPError as error:
        fail(f"Controller token exchange failed: HTTP {error.code}")
    return data["access_token"]


def required(status, value, name):
    if status != 200:
        fail(f"{name} check failed: HTTP {status}, {value.get('error', {}).get('code', 'unknown')}")
    return value


def policy_check(config, token, journal):
    assignment_id = config["policy_assignment_id"]
    status, assignment = arm("GET", assignment_id, POLICY_API, token, journal, "policy_assignment_read")
    assignment = required(status, assignment, "policy assignment")
    props = assignment.get("properties", {})
    if props.get("enforcementMode", "Default") != "Default":
        fail("Runtime role policy enforcement is disabled")
    if props.get("notScopes") or props.get("overrides") or props.get("resourceSelectors"):
        fail("Runtime role policy assignment has exclusions or overrides")
    definition_id = config["policy_definition_id"]
    if props.get("policyDefinitionId", "").lower() != definition_id.lower():
        fail("Runtime role policy points to an unexpected definition")
    status, definition = arm("GET", definition_id, POLICY_DEFINITION_API, token, journal, "policy_definition_read")
    definition = required(status, definition, "policy definition")
    rule = definition.get("properties", {}).get("policyRule", {})
    if rule != expected_policy_rule():
        fail("Runtime role policy rule has changed")
    status, exemptions = arm("GET", config["workload_scope"] + "/providers/Microsoft.Authorization/policyExemptions",
                             EXEMPTION_API, token, journal, "policy_exemptions_read",
                             query={"$filter": f"policyAssignmentId eq '{assignment_id}'"})
    exemptions = required(status, exemptions, "policy exemptions")
    if exemptions.get("nextLink"):
        fail("Policy exemption readback is paginated; review all pages before granting")
    if exemptions.get("value"):
        fail("Runtime role policy has an exemption at the workload scope")


def expected_policy_rule():
    def forbidden(alias):
        return {"count": {"field": alias, "where": {"anyOf": [
            {"value": "[current()]", "like": "Microsoft.Authorization/*"},
            {"value": "[current()]", "contains": "*"},
        ]}}, "greater": 0}
    return {"if": {"allOf": [
        {"field": "type", "equals": "Microsoft.Authorization/roleDefinitions"},
        {"anyOf": [
            forbidden("Microsoft.Authorization/roleDefinitions/permissions[*].actions[*]"),
            forbidden("Microsoft.Authorization/roleDefinitions/permissions[*].dataActions[*]"),
        ]},
    ]}, "then": {"effect": "deny"}}


def role_guid(role_id, config):
    sub = re.escape(config["subscription_id"])
    pattern = rf"^/subscriptions/{sub}(?:/resourceGroups/[^/]+)?/providers/Microsoft\.Authorization/roleDefinitions/([0-9a-fA-F-]{{36}})$"
    match = re.fullmatch(pattern, role_id, re.IGNORECASE)
    if not match:
        fail("Role definition ID is outside the expected subscription")
    try:
        return str(uuid.UUID(match.group(1)))
    except ValueError:
        fail("Role definition ID contains an invalid GUID")


def role_check(config, guid, token, journal):
    endpoint = config["workload_scope"] + "/providers/Microsoft.Authorization/roleDefinitions/" + guid
    status, role = arm("GET", endpoint, ROLE_API, token, journal, "runtime_role_read")
    role = required(status, role, "runtime role")
    props = role.get("properties", {})
    if props.get("type") != "CustomRole":
        fail("Only custom runtime roles can be assigned")
    if {x.lower() for x in props.get("assignableScopes", [])} != {config["workload_scope"].lower()}:
        fail("Runtime role assignable scopes differ from the workload group")
    if str(role.get("name", "")).lower() != guid:
        fail("Runtime role GUID does not match its ARM readback")
    permissions = props.get("permissions") or []
    if not permissions:
        fail("Runtime role has no permission block")
    for block in permissions:
        for field in ("actions", "dataActions"):
            for action in block.get(field, []):
                if not isinstance(action, str) or "*" in action or action.lower().startswith("microsoft.authorization/"):
                    fail("Runtime role contains a forbidden permission")


def principal_check(config, request_data, token, journal):
    resource_id = request_data["principal_resource_id"]
    prefix = config["workload_scope"] + "/providers/Microsoft.ManagedIdentity/userAssignedIdentities/"
    if not resource_id.lower().startswith(prefix.lower()) or "/" in resource_id[len(prefix):]:
        fail("Recipient identity is not a workload-group user-assigned identity")
    status, identity = arm("GET", resource_id, IDENTITY_API, token, journal, "runtime_identity_read")
    identity = required(status, identity, "runtime identity")
    actual = identity.get("properties", {}).get("principalId", "")
    expected = request_data["principal_id"]
    if actual.lower() != expected.lower() or not actual:
        fail("Recipient identity principal ID does not match ARM")


def validate_config(config, request_data):
    sub = str(uuid.UUID(config["subscription_id"]))
    uuid.UUID(config["tenant_id"])
    uuid.UUID(config["controller_client_id"])
    scope = config["workload_scope"]
    if not re.fullmatch(rf"/subscriptions/{re.escape(sub)}/resourceGroups/[A-Za-z0-9-]+", scope, re.IGNORECASE):
        fail("Controller workload scope is invalid")
    if request_data["principal_id"].lower() in {x.lower() for x in config["protected_principal_ids"]}:
        fail("Recipient is a protected principal")
    uuid.UUID(request_data["principal_id"])
    if not config["policy_assignment_id"].lower().startswith((scope + "/providers/Microsoft.Authorization/policyAssignments/").lower()):
        fail("Policy assignment is outside workload scope")
    if not config["policy_definition_id"].lower().startswith((f"/subscriptions/{sub}/providers/Microsoft.Authorization/policyDefinitions/").lower()):
        fail("Policy definition is outside subscription")


def execute(config, request_data, operation, token, journal):
    validate_config(config, request_data)
    policy_check(config, token, journal)
    guid = role_guid(request_data["role_definition_id"], config)
    canonical_role_id = f"/subscriptions/{config['subscription_id']}/providers/Microsoft.Authorization/roleDefinitions/{guid}"
    principal = request_data["principal_id"]
    assignment_guid = str(uuid.uuid5(uuid.NAMESPACE_URL, f"{config['workload_scope'].lower()}/braintrust-runtime/{guid}/{principal.lower()}"))
    assignment_id = config["workload_scope"] + "/providers/Microsoft.Authorization/roleAssignments/" + assignment_guid
    if operation == "ensure":
        role_check(config, guid, token, journal)
        principal_check(config, request_data, token, journal)
    status, existing = arm("GET", assignment_id, ROLE_API, token, journal, "assignment_read")
    if status not in (200, 404):
        fail(f"Assignment read failed: HTTP {status}")
    if status == 200:
        props = existing.get("properties", {})
        if props.get("principalId", "").lower() != principal.lower() or props.get("roleDefinitionId", "").lower() != canonical_role_id.lower():
            fail("Deterministic assignment ID is occupied by a different grant")
        if operation == "ensure":
            record(journal, "assignment_unchanged", assignment_id=assignment_id)
            return assignment_id
    if operation == "remove":
        if status == 404:
            record(journal, "assignment_already_absent", assignment_id=assignment_id)
            return assignment_id
        status, value = arm("DELETE", assignment_id, ROLE_API, token, journal, "assignment_delete")
        if status not in (200, 204):
            fail(f"Assignment delete failed: HTTP {status}, {value.get('error', {}).get('code', 'unknown')}")
        return assignment_id
    body = {"properties": {"roleDefinitionId": canonical_role_id, "principalId": principal, "principalType": "ServicePrincipal"}}
    status, value = arm("PUT", assignment_id, ROLE_API, token, journal, "assignment_create", body)
    if status not in (200, 201):
        fail(f"Assignment create failed: HTTP {status}, {value.get('error', {}).get('code', 'unknown')}")
    return assignment_id


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("operation", choices=["ensure", "remove"])
    parser.add_argument("--config", required=True)
    parser.add_argument("--request", required=True)
    parser.add_argument("--assertion-file", required=True)
    parser.add_argument("--journal", required=True)
    args = parser.parse_args()
    config = read_json(args.config)
    request_data = read_json(args.request)
    journal = Path(args.journal)
    journal.parent.mkdir(parents=True, exist_ok=True)
    token = exchange(config, Path(args.assertion_file).read_text().strip())
    try:
        assignment_id = execute(config, request_data, args.operation, token, journal)
        print(json.dumps({"result": "ok", "assignment_id": assignment_id}))
    except Exception as error:
        record(journal, "controller_failed", operation=args.operation, reason=str(error))
        raise


if __name__ == "__main__":
    main()

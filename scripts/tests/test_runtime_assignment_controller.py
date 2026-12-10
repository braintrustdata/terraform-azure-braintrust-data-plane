import importlib.util
import tempfile
import unittest
from pathlib import Path
from unittest import mock


SCRIPT = Path(__file__).resolve().parents[1] / "runtime-assignment-controller.py"
spec = importlib.util.spec_from_file_location("runtime_assignment_controller", SCRIPT)
controller = importlib.util.module_from_spec(spec)
spec.loader.exec_module(controller)

SUB = "11111111-1111-4111-8111-111111111111"
TENANT = "22222222-2222-4222-8222-222222222222"
WORK = f"/subscriptions/{SUB}/resourceGroups/workload"
POLICY = WORK + "/providers/Microsoft.Authorization/policyAssignments/runtime-role-content"
DEFINITION = f"/subscriptions/{SUB}/providers/Microsoft.Authorization/policyDefinitions/runtime-role-content"
ROLE = f"/subscriptions/{SUB}/providers/Microsoft.Authorization/roleDefinitions/33333333-3333-4333-8333-333333333333"
PRINCIPAL = "44444444-4444-4444-8444-444444444444"
DEPLOYMENT = "55555555-5555-4555-8555-555555555555"


def config():
    return {
        "subscription_id": SUB,
        "tenant_id": TENANT,
        "controller_client_id": "66666666-6666-4666-8666-666666666666",
        "workload_scope": WORK,
        "policy_assignment_id": POLICY,
        "policy_definition_id": DEFINITION,
        "protected_principal_ids": [DEPLOYMENT],
    }


def request():
    return {
        "role_definition_id": ROLE,
        "principal_id": PRINCIPAL,
        "principal_resource_id": WORK + "/providers/Microsoft.ManagedIdentity/userAssignedIdentities/runtime",
    }


class ControllerBoundaryTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.journal = Path(self.temp.name) / "events.jsonl"

    def test_policy_exemption_blocks_assignment(self):
        replies = [
            (200, {"properties": {"enforcementMode": "Default", "policyDefinitionId": DEFINITION}}),
            (200, {"properties": {"policyRule": controller.expected_policy_rule()}}),
            (200, {"value": [{"id": "exemption"}]}),
        ]
        with mock.patch.object(controller, "arm", side_effect=replies) as arm:
            with self.assertRaisesRegex(RuntimeError, "has an exemption"):
                controller.policy_check(config(), "token", self.journal)
        self.assertEqual(arm.call_count, 3)

    def test_protected_recipient_stops_before_cloud_call(self):
        target = request()
        target["principal_id"] = DEPLOYMENT
        with mock.patch.object(controller, "arm", side_effect=AssertionError("must not call ARM")):
            with self.assertRaisesRegex(RuntimeError, "protected principal"):
                controller.execute(config(), target, "ensure", "token", self.journal)

    def test_forbidden_custom_role_permission_blocks_assignment(self):
        role = {"name": ROLE.rsplit("/", 1)[1], "properties": {
            "type": "CustomRole", "assignableScopes": [WORK],
            "permissions": [{"actions": ["Microsoft.Authorization/roleAssignments/write"], "dataActions": []}],
        }}
        with mock.patch.object(controller, "arm", return_value=(200, role)):
            with self.assertRaisesRegex(RuntimeError, "forbidden permission"):
                controller.role_check(config(), ROLE.rsplit("/", 1)[1], "token", self.journal)

    def test_mismatched_existing_grant_cannot_be_deleted(self):
        existing = {"properties": {
            "principalId": "77777777-7777-4777-8777-777777777777",
            "roleDefinitionId": ROLE,
        }}
        with mock.patch.object(controller, "policy_check"), mock.patch.object(controller, "arm", return_value=(200, existing)) as arm:
            with self.assertRaisesRegex(RuntimeError, "occupied by a different grant"):
                controller.execute(config(), request(), "remove", "token", self.journal)
        self.assertEqual(arm.call_count, 1)
        self.assertEqual(arm.call_args.args[0], "GET")


if __name__ == "__main__":
    unittest.main()

import copy
import json
from pathlib import Path
import unittest
from render_values import build_values


class AzureValuesContract(unittest.TestCase):
    def setUp(self):
        self.outputs = json.loads((Path(__file__).parent / "fixtures/terraform-output.json").read_text())

    def test_identity_is_shared_by_both_service_accounts_and_csi(self):
        result = build_values(self.outputs)
        self.assertEqual(result["azure"]["keyVaultCSIclientID"], result["api"]["serviceAccount"]["azureClientId"])
        self.assertEqual(result["azure"]["keyVaultCSIclientID"], result["brainstore"]["serviceAccount"]["azureClientId"])
        self.assertNotIn("must-not-appear", json.dumps(result))

    def test_default_terraform_example_outputs(self):
        del self.outputs["helm_object_storage_values"]
        self.outputs["storage_account_name"] = {"value": "btazurefixturestorage", "sensitive": False}
        del self.outputs["braintrust_org_name"]
        self.assertEqual(build_values(self.outputs, "Test org")["objectStorage"]["azure"]["responseContainer"], "responses")

    def test_existing_vault_name_can_be_supplied(self):
        self.outputs["key_vault_name"]["value"] = ""
        self.assertEqual(build_values(self.outputs, key_vault_name="existing-test-vault")["azure"]["keyVaultName"], "existing-test-vault")

    def test_missing_empty_and_invalid_ids_fail(self):
        for value in [None, "", "not-an-id", 123]:
            with self.subTest(value=value):
                data = copy.deepcopy(self.outputs)
                data["workload_identity_client_id"]["value"] = value
                with self.assertRaises(ValueError):
                    build_values(data)

    def test_selected_sensitive_output_is_rejected(self):
        self.outputs["key_vault_name"]["sensitive"] = True
        with self.assertRaises(ValueError):
            build_values(self.outputs)

    def test_raw_output_values_are_accepted(self):
        raw = {name: data["value"] for name, data in self.outputs.items()}
        self.assertEqual(build_values(raw)["global"]["namespace"], "braintrust")

    def test_missing_selected_output_fails(self):
        del self.outputs["workload_identity_client_id"]
        with self.assertRaises(ValueError):
            build_values(self.outputs)

    def test_malformed_storage_output_fails(self):
        self.outputs["helm_object_storage_values"]["value"] = None
        with self.assertRaises(ValueError):
            build_values(self.outputs)

    def test_wildcard_org_is_not_a_single_org_reference(self):
        with self.assertRaises(ValueError):
            build_values(self.outputs, "*")


if __name__ == "__main__":
    unittest.main()

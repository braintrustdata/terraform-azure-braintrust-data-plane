import importlib.util
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest import mock

spec = importlib.util.spec_from_file_location("deployment_executor", Path(__file__).parents[1] / "deployment_executor.py")
executor = importlib.util.module_from_spec(spec)
spec.loader.exec_module(executor)

IDENTITY = {"tenant_id": "tenant", "client_id": "client", "principal_id": "principal"}
WORKLOAD = {"state_backend": {"subscription_id": "subscription"}, "evidence": {}}


class FakeSource:
    assertion_expire = 9999999999

    def __init__(self, *args):
        pass

    def get(self, force=False):
        return "test-assertion"

    def azure(self, scope):
        return "test-azure-token"

    def redact(self, value):
        return str(value).replace("test-assertion", "<redacted>")


class ExecutorLifecycleTests(unittest.TestCase):
    def test_renewal_failure_interrupts_child_and_removes_assertion(self):
        class FailingRenewal(FakeSource):
            def get(self, force=False):
                if force:
                    raise RuntimeError("refresh unavailable")
                return super().get(force)

        with tempfile.TemporaryDirectory() as temp, mock.patch.object(executor, "Source", FailingRenewal):
            operation = Path(temp) / "operation"
            with self.assertRaisesRegex(RuntimeError, "Assertion renewal failed"):
                executor.run(IDENTITY, WORKLOAD, "profile", operation,
                    [sys.executable, "-c", "import signal,time; signal.signal(signal.SIGINT, lambda *args: exit(130)); time.sleep(30)"],
                    refresh_seconds=0.1, upload=False)
            self.assertFalse((operation / "assertion.jwt").exists())
            events = [json.loads(line) for line in (operation / "events.jsonl").read_text().splitlines()]
            self.assertEqual(events[-1]["event"], "operation_failed")

    def test_child_has_only_deployment_azure_auth_and_caller_variables(self):
        with mock.patch.dict(os.environ, {"ARM_CLIENT_SECRET": "admin-secret", "AWS_SESSION_TOKEN": "source-token", "AZURE_CONFIG_DIR": "/operator/admin-cache", "TF_VAR_example": "caller-input"}):
            env = executor.child_environment(IDENTITY, "subscription", Path("/private/assertion.jwt"))
        self.assertNotIn("ARM_CLIENT_SECRET", env)
        self.assertNotIn("AWS_SESSION_TOKEN", env)
        self.assertEqual(env["ARM_USE_CLI"], "false")
        self.assertEqual(env["ARM_CLIENT_ID"], "client")
        self.assertEqual(env["AZURE_CLIENT_ID"], "client")
        self.assertEqual(env["AZURE_FEDERATED_TOKEN_FILE"], "/private/assertion.jwt")
        self.assertEqual(env["AZURE_CONFIG_DIR"], "/private/azure-cli")
        self.assertEqual(env["TF_VAR_example"], "caller-input")

    def test_nonzero_child_exit_is_preserved_and_assertion_removed(self):
        with tempfile.TemporaryDirectory() as temp, mock.patch.object(executor, "Source", FakeSource):
            operation = Path(temp) / "operation"
            result = executor.run(IDENTITY, WORKLOAD, "profile", operation,
                [sys.executable, "-c", "import os, pathlib; p=pathlib.Path(os.environ['ARM_OIDC_TOKEN_FILE_PATH']); assert p.stat().st_mode & 0o777 == 0o600; raise SystemExit(7)"], upload=False)
            self.assertEqual(result, 7)
            self.assertFalse((operation / "assertion.jwt").exists())
            events = [json.loads(line) for line in (operation / "events.jsonl").read_text().splitlines()]
            self.assertEqual(events[-1]["exit_code"], 7)
            self.assertNotIn("test-assertion", json.dumps(events))

    def test_failure_before_child_start_preserves_local_journal_and_removes_assertion(self):
        with tempfile.TemporaryDirectory() as temp, mock.patch.object(executor, "Source", FakeSource), mock.patch.object(executor.Journal, "emit", side_effect=RuntimeError("evidence unavailable")), mock.patch.object(executor.subprocess, "Popen") as child:
            operation = Path(temp) / "operation"
            with self.assertRaisesRegex(RuntimeError, "evidence unavailable"):
                executor.run(IDENTITY, WORKLOAD, "profile", operation, ["terraform"], upload=True)
            child.assert_not_called()
            self.assertFalse((operation / "assertion.jwt").exists())

    def test_atomic_refresh_keeps_restrictive_mode_and_replaces_complete_value(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / "assertion.jwt"
            executor.atomic_assertion(path, "old")
            executor.atomic_assertion(path, "new")
            self.assertEqual(path.read_text(), "new")
            self.assertEqual(path.stat().st_mode & 0o777, 0o600)
            self.assertEqual([p.name for p in Path(temp).iterdir()], ["assertion.jwt"])


if __name__ == "__main__":
    unittest.main()

import json
import os
import sys
import unittest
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


if __name__ == "__main__":
    unittest.main()

"""Exercise the installer's certificates with OpenSSL strict verification."""

import datetime
import json
from pathlib import Path
import ssl
import tempfile
import unittest
from unittest import mock

from cryptography import x509
from cryptography.hazmat.primitives import hashes

import installer
from test_installer import FakeSecrets, NAMES


HOSTNAME = "nodes.example.sandbox.internal"


def legacy_certificate(subject, issuer, issuer_key, public_key, extensions):
    """Generate the certificate format used before key identifiers were added."""
    now = datetime.datetime.now(datetime.timezone.utc)
    builder = (x509.CertificateBuilder()
               .subject_name(subject).issuer_name(issuer).public_key(public_key)
               .serial_number(x509.random_serial_number())
               .not_valid_before(now - datetime.timedelta(minutes=5))
               .not_valid_after(now + datetime.timedelta(days=3650)))
    for extension, critical in extensions:
        builder = builder.add_extension(extension, critical=critical)
    return builder.sign(issuer_key, hashes.SHA256())


class TlsCompatibilityTest(unittest.TestCase):
    def setUp(self):
        self.secrets = FakeSecrets()
        self.bundles = installer.tls_bundles(self.secrets, NAMES, HOSTNAME)

    def handshake(self, bundles, hostname=HOSTNAME):
        """Complete real mutual TLS over memory BIOs without network access."""
        with tempfile.TemporaryDirectory() as directory:
            contexts = []
            for kind, purpose in (("client", ssl.Purpose.SERVER_AUTH), ("server", ssl.Purpose.CLIENT_AUTH)):
                bundle = bundles[kind]
                certificate = Path(directory, kind + ".pem")
                key = Path(directory, kind + ".key")
                certificate.write_text(bundle["cert"])
                key.touch(mode=0o600)
                key.write_text(bundle["key"])
                context = ssl.create_default_context(purpose, cadata=bundle["ca_cert"])
                context.verify_mode = ssl.CERT_REQUIRED
                context.verify_flags |= ssl.VERIFY_X509_STRICT
                context.load_cert_chain(certificate, key)
                contexts.append(context)

            incoming = [ssl.MemoryBIO(), ssl.MemoryBIO()]
            outgoing = [ssl.MemoryBIO(), ssl.MemoryBIO()]
            peers = [contexts[0].wrap_bio(incoming[0], outgoing[0], server_hostname=hostname),
                     contexts[1].wrap_bio(incoming[1], outgoing[1], server_side=True)]
            complete = [False, False]
            for _ in range(10):
                for index, peer in enumerate(peers):
                    if not complete[index]:
                        try:
                            peer.do_handshake()
                            complete[index] = True
                        except ssl.SSLWantReadError:
                            pass
                    data = outgoing[index].read()
                    if data:
                        incoming[1 - index].write(data)
                if all(complete):
                    self.assertTrue(all(peer.getpeercert() for peer in peers))
                    peers[0].write(b"loop")
                    incoming[1].write(outgoing[0].read())
                    self.assertEqual(peers[1].read(4), b"loop")
                    return
            self.fail("TLS handshake did not complete")

    def test_key_identifiers_match_the_subject_and_issuer(self):
        seed = json.loads(self.secrets.values["seed"])
        for kind in ("server", "client"):
            ca = x509.load_pem_x509_certificate(seed[kind]["cert"].encode())
            leaf = x509.load_pem_x509_certificate(self.bundles[kind]["cert"].encode())
            ca_ski = ca.extensions.get_extension_for_class(x509.SubjectKeyIdentifier).value.digest
            for certificate in (ca, leaf):
                with self.subTest(kind=kind, subject=certificate.subject):
                    ski = certificate.extensions.get_extension_for_class(x509.SubjectKeyIdentifier)
                    aki = certificate.extensions.get_extension_for_class(x509.AuthorityKeyIdentifier)
                    self.assertFalse(ski.critical)
                    self.assertFalse(aki.critical)
                    self.assertEqual(ski.value.digest,
                                     x509.SubjectKeyIdentifier.from_public_key(certificate.public_key()).digest)
                    self.assertEqual(aki.value.key_identifier, ca_ski)

    def test_strict_mutual_tls(self):
        self.handshake(self.bundles)

    def test_strict_tls_rejects_wrong_hostname(self):
        with self.assertRaises(ssl.SSLCertVerificationError):
            self.handshake(self.bundles, hostname="other.example.sandbox.internal")

    def test_strict_tls_rejects_untrusted_client(self):
        other = installer.tls_bundles(FakeSecrets(), NAMES, HOSTNAME)
        bundles = {**self.bundles, "client": {**other["client"], "ca_cert": self.bundles["client"]["ca_cert"]}}
        with self.assertRaises(ssl.SSLCertVerificationError):
            self.handshake(bundles)

    def test_strict_tls_rejects_untrusted_server(self):
        other = installer.tls_bundles(FakeSecrets(), NAMES, HOSTNAME)
        bundles = {**self.bundles, "server": {**other["server"], "ca_cert": self.bundles["server"]["ca_cert"]}}
        with self.assertRaises(ssl.SSLCertVerificationError):
            self.handshake(bundles)

    def test_strict_tls_rejects_the_legacy_format(self):
        with mock.patch.object(installer, "_certificate", legacy_certificate):
            legacy = installer.tls_bundles(FakeSecrets(), NAMES, HOSTNAME)
        with self.assertRaises(ssl.SSLCertVerificationError):
            self.handshake(legacy)

    def test_existing_legacy_bundles_are_preserved(self):
        secrets = FakeSecrets()
        with mock.patch.object(installer, "_certificate", legacy_certificate):
            first = installer.tls_bundles(secrets, NAMES, HOSTNAME)
        before = dict(secrets.values)
        secrets.writes.clear()
        with mock.patch.object(installer, "create_ca", side_effect=AssertionError("unexpected CA replacement")), \
                mock.patch.object(installer, "create_identity", side_effect=AssertionError("unexpected leaf replacement")):
            second = installer.tls_bundles(secrets, NAMES, HOSTNAME)
        self.assertEqual(second, first)
        self.assertEqual(secrets.values, before)
        self.assertEqual(secrets.writes, [])


if __name__ == "__main__":
    unittest.main()

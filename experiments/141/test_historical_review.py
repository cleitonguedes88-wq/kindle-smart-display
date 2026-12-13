"""Use the real signed V1.4.0 fixture; no private production key."""
from pathlib import Path
import unittest
from historical_review import review, MIN_TIME, openssl

ROOT = Path(__file__).resolve().parents[2]
RAW = (ROOT / "ksd-manifest.txt").read_bytes()
SIG = (ROOT / "ksd-manifest.sig").read_bytes()
PAYLOAD = (ROOT / "ksd-main.lua").read_bytes()
PEM = (ROOT / "ksd_public.pem").read_bytes()
EXPIRY = 1799712000
EXPECTED = dict(sequence=13, version="1.4.0",
                base="d414a81f6dd5a5b46f44c64c4c41a6a1ff6095ff4facb8270354d9cad4a71eb2",
                active="6f95bb47ba2873f3b3d2cda3e0027b3933c1c5de991c2669aa8dfe98d5d6c625")


def check(**changes):
    args = dict(raw=RAW, sig=SIG, payload=PAYLOAD, pem=PEM,
                now=EXPIRY-1, **EXPECTED)
    args.update(changes)
    return review(**args)


class HistoricalReviewTests(unittest.TestCase):
    def test_real_signature_valid_and_expired(self):
        for now, expected in ((EXPIRY-1, "valid"), (EXPIRY, "expired"),
                              (EXPIRY+86400, "expired")):
            with self.subTest(now=now):
                result = check(now=now)
                self.assertEqual(result.manifest_time, expected)
                self.assertEqual(result.sequence, 13)
                self.assertEqual(result.payload_sha256, EXPECTED["active"])
                self.assertFalse(result.write_authorized)

    def test_signed_expiry_tampering(self):
        # Still syntactically valid, same payload/identity and plausible time;
        # cryptographic verification must reject the modified signed bytes.
        with self.assertRaises(ValueError):
            check(raw=RAW.replace(b"1799712000", b"1799712001"))

    def test_bad_signature(self):
        for sig in (SIG[:-1], bytes([SIG[0] ^ 1])+SIG[1:], b"\0"*384):
            with self.subTest(sig=sig[:4]), self.assertRaises(ValueError):
                check(sig=sig)

    def test_payload_tampering(self):
        for payload in (PAYLOAD+b"x", bytes([PAYLOAD[0]^1])+PAYLOAD[1:]):
            with self.assertRaises(ValueError):
                check(payload=payload)

    def test_identity_mismatch(self):
        for changes in (dict(sequence=14), dict(version="1.4.1"),
                        dict(base="a"*64), dict(active="b"*64),
                        dict(sequence=True)):
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                check(**changes)

    def test_clock_rejection(self):
        for now in (MIN_TIME-1, EXPIRY-45*86400-1, True, float(EXPIRY),
                    10_000_000_000):
            with self.subTest(now=now), self.assertRaises(ValueError):
                check(now=now)

    def test_wrong_public_key(self):
        # CI-only disposable key, never saved in the repository.
        private = openssl("genpkey", "-algorithm", "RSA", "-pkeyopt", "rsa_keygen_bits:3072")
        wrong = openssl("pkey", "-pubout", input_bytes=private)
        with self.assertRaisesRegex(ValueError, "pin mismatch"):
            check(pem=wrong)
        with self.assertRaises(ValueError):
            check(pem=b"not a public key")

    def test_structure(self):
        for raw in (RAW[:-1], RAW+b"extra=x\n", RAW.replace(b"\n", b"\r\n"),
                    RAW.replace(b"channel=stable", b"channel=test-only")):
            with self.assertRaises(ValueError):
                check(raw=raw)


if __name__ == "__main__":
    unittest.main()

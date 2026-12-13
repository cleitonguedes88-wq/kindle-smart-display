import hashlib
import unittest
from validate_ota_manifest import (parse_manifest, check_payload, check_progression,
                                   check_device_eligibility, MAX_SEQUENCE, MAX_PAYLOAD,
                                   MAX_VALIDITY, MIN_TIME)

NOW = MIN_TIME + 86400
NAME = "ksd-manifest.txt"
PAYLOAD = b"test payload\n"
DIGEST = hashlib.sha256(PAYLOAD).hexdigest()


def manifest(**changes):
    fields = dict(project="kindle-smart-display", channel="stable", sequence="12",
                  version="1.3.0", expires=str(NOW + 1000), size=str(len(PAYLOAD)),
                  sha256=DIGEST, base_sha256="a"*64, payload="ksd-main.lua")
    fields.update(changes)
    return ("KSD-OTA-RELEASE-V1\n" + "".join(f"{k}={v}\n" for k, v in fields.items())).encode()


class ManifestTests(unittest.TestCase):
    def parse(self, raw):
        return parse_manifest(raw, NAME, NOW)

    def test_valid(self):
        check_payload(self.parse(manifest()), PAYLOAD)

    def test_invalid_fields(self):
        for field, value in [
            ("project", "other"), ("channel", "test-only"), ("payload", "../ksd-main.lua"),
            ("sequence", "0"), ("sequence", "-1"), ("sequence", "01"),
            ("sequence", "9007199254740992"), ("sequence", "1e2"),
            ("size", "0"), ("expires", str(NOW)), ("expires", str(NOW-1)),
            ("sha256", "a"*63), ("sha256", "A"*64),
            ("base_sha256", "x"*64), ("version", "1.3"), ("version", "1"*21+".2.3"),
        ]:
            with self.subTest(field=field, value=value), self.assertRaises(ValueError):
                self.parse(manifest(**{field: value}))

    def test_invalid_structure(self):
        raw = manifest()
        for sample in [b"", raw[:-1], raw.replace(b"\n", b"\r\n"),
                       raw.replace(b"KSD-OTA-RELEASE-V1", b"OTHER"),
                       raw + b"sequence=12\n", raw + b"unknown=x\n",
                       raw.replace(b"version=1.3.0\n", b""),
                       raw + b"\n", raw + b"x=y=z\n", raw + b"\xff\n",
                       raw + b"x"*4096]:
            with self.subTest(sample=sample[:50]), self.assertRaises(ValueError):
                self.parse(sample)

    def test_payload_changes(self):
        fields = self.parse(manifest())
        for changed in [PAYLOAD+b"x", b"X"+PAYLOAD[1:]]:
            with self.subTest(changed=changed), self.assertRaises(ValueError):
                check_payload(fields, changed)

    def test_progression(self):
        base = manifest()
        check_progression(base, base, NOW)
        check_progression(manifest(sequence="13"), base, NOW)
        for changed in [manifest(sequence="11"), manifest(version="1.3.1"),
                        manifest(expires=str(NOW+2000))]:
            with self.subTest(changed=changed), self.assertRaises(ValueError):
                check_progression(changed, base, NOW)

    def test_device_limits(self):
        for changes in [
            dict(sequence=str(MAX_SEQUENCE + 1)), dict(size=str(MAX_PAYLOAD+1)),
            dict(expires=str(NOW+MAX_VALIDITY+1)), dict(expires="0"*11),
            dict(size="0"*8), dict(version="1"*21+".2.3"),
        ]:
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                self.parse(manifest(**changes))
        self.parse(manifest(sequence=str(MAX_SEQUENCE), size=str(MAX_PAYLOAD),
                            expires=str(NOW+MAX_VALIDITY), version="1"*20+".2.3"))
        with self.assertRaises(ValueError):
            parse_manifest(manifest(), NAME, MIN_TIME-1)
        raw = manifest().replace(b"project=kindle-smart-display\nchannel=stable\n",
                                 b"channel=stable\nproject=kindle-smart-display\n")
        with self.assertRaises(ValueError):
            self.parse(raw)

    def test_device_eligibility(self):
        fields = self.parse(manifest(sequence="13"))
        check_device_eligibility(fields, 12, "a"*64)
        for highest, active, pending in [(13,"a"*64,"-"), (14,"a"*64,"-"),
                                         (12,"b"*64,"-"), (12,"a"*64,DIGEST)]:
            with self.subTest(highest=highest, active=active, pending=pending), self.assertRaises(ValueError):
                check_device_eligibility(fields, highest, active, pending)
        same = self.parse(manifest(sequence="13", base_sha256=DIGEST))
        with self.assertRaises(ValueError):
            check_device_eligibility(same, 12, DIGEST)

    def test_bytecode_rejected(self):
        payload = b"\x1bLua"
        fields = self.parse(manifest(size=str(len(payload)), sha256=hashlib.sha256(payload).hexdigest()))
        with self.assertRaises(ValueError):
            check_payload(fields, payload)

    def test_new_payload_requires_published_base(self):
        different = "b"*64
        check_progression(manifest(sequence="13", sha256=different, base_sha256=DIGEST), manifest(), NOW)
        with self.assertRaises(ValueError):
            check_progression(manifest(sequence="13", sha256=different), manifest(), NOW)

    def test_expired_baseline_can_be_renewed(self):
        check_progression(manifest(sequence="13"), manifest(expires=str(NOW-1)), NOW)

    def test_historical_fixture_expiry_not_release_gate(self):
        raw = manifest(channel="test-only", payload="ota-4b-payload.txt", expires=str(NOW-1))
        raw = raw.replace(b"KSD-OTA-RELEASE-V1", b"KSD-OTA-TEST-V1")
        raw = b"\n".join(line for line in raw.split(b"\n") if not line.startswith((b"version=", b"base_sha256=")))
        parse_manifest(raw, "ota-4b-manifest.txt", NOW, check_expiry=False)
        with self.assertRaises(ValueError):
            parse_manifest(raw, "ota-4b-manifest.txt", NOW)


if __name__ == "__main__":
    unittest.main()

import tempfile
import unittest
import zipfile
from pathlib import Path
from build_service import read_delta, build, MEMBER

DELTA = Path(__file__).with_name("service.patch.zlib.b64")

class RecipeTests(unittest.TestCase):
    def test_pinned_delta(self):
        raw = read_delta(DELTA)
        self.assertEqual(len(raw), 10912)
        self.assertTrue(raw.startswith(b"--- service.original.lua\n+++ service.experimental.lua\n"))

    def test_modified_delta(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp)/"delta"
            data = DELTA.read_bytes().strip()
            path.write_bytes((b"A" if data[:1] != b"A" else b"B") + data[1:])
            with self.assertRaises((ValueError, __import__('zlib').error)):
                read_delta(path)

    def test_reject_wrong_source(self):
        with tempfile.TemporaryDirectory() as tmp:
            source, out = Path(tmp)/"original.zip", Path(tmp)/"out.lua"
            with zipfile.ZipFile(source, "w") as z:
                z.writestr(MEMBER, b"x"*15925)
            with self.assertRaisesRegex(ValueError, "SHA-256 mismatch"):
                build(source, out, DELTA)
            self.assertFalse(out.exists())

    def test_existing_output_preserved(self):
        with tempfile.TemporaryDirectory() as tmp:
            source, out = Path(tmp)/"missing.zip", Path(tmp)/"out.lua"
            out.write_bytes(b"preserve")
            with self.assertRaisesRegex(ValueError, "already exists"):
                build(source, out, DELTA)
            self.assertEqual(out.read_bytes(), b"preserve")

if __name__ == "__main__":
    unittest.main()

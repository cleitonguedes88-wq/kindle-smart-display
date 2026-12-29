"""Exercise remote preparation with real Git objects and a disposable RSA key."""
import hashlib
import os
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import prepare_remote_release as remote
from ota_transitions import set_digest, metadata


def git(*args):
    return subprocess.check_output(["git", *args], stderr=subprocess.PIPE).decode().strip()


def openssl(*args):
    return subprocess.check_output(["openssl", *args], stderr=subprocess.PIPE)


class RemoteReleaseTest(unittest.TestCase):
    def test_immutable_candidate_and_approved_manifest(self):
        original_dir = Path.cwd()
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            origin = root / "origin.git"
            work = root / "work"
            work.mkdir()
            try:
                os.chdir(work)
                git("init", "-b", "main")
                git("init", "--bare", "-b", "main", str(origin))
                git("config", "user.name", "Disposable test")
                git("config", "user.email", "test@example.invalid")
                git("remote", "add", "origin", str(origin))
                key = root / "disposable.pem"
                openssl("genpkey", "-algorithm", "RSA", "-pkeyopt", "rsa_keygen_bits:3072", "-out", str(key))
                openssl("pkey", "-in", str(key), "-pubout", "-out", "ksd_public.pem")
                fingerprint = hashlib.sha256(openssl("pkey", "-pubin", "-in", "ksd_public.pem", "-outform", "DER")).hexdigest()
                now = 1797400000
                old = b'-- Kindle Smart Display V1.4.2\ntext("V1.4.2",0)\n'
                new = old.replace(b"1.4.2", b"1.4.3")
                old_hash = hashlib.sha256(old).hexdigest()
                new_hash = hashlib.sha256(new).hexdigest()
                Path("ksd-main.lua").write_bytes(old)
                Path("ksd-manifest.txt").write_bytes((
                    "KSD-OTA-RELEASE-V1\nproject=kindle-smart-display\nchannel=stable\n"
                    "sequence=15\nversion=1.4.2\n"
                    f"expires={now+30*86400}\nsize={len(old)}\nsha256={old_hash}\n"
                    f"base_sha256={'a'*64}\npayload=ksd-main.lua\n"
                ).encode("ascii"))
                openssl("dgst", "-sha256", "-sign", str(key), "-out", "ksd-manifest.sig", "ksd-manifest.txt")
                git("add", "--", "ksd-main.lua", "ksd-manifest.txt", "ksd-manifest.sig", "ksd_public.pem")
                git("commit", "-m", "baseline")
                base = git("rev-parse", "HEAD")
                git("push", "origin", "main")
                git("checkout", "-b", "candidate")
                Path("ksd-main.lua").write_bytes(new)
                git("add", "--", "ksd-main.lua")
                git("commit", "-m", "candidate")
                candidate = git("rev-parse", "HEAD")
                git("push", "origin", "candidate")
                git("checkout", "--detach", base)
                env = {
                    "GITHUB_SHA": base, "GITHUB_REF": "refs/heads/main",
                    "GITHUB_REPOSITORY": "cleitonguedes88-wq/kindle-smart-display",
                    "CANDIDATE_SHA": candidate, "PAYLOAD_SHA256": new_hash,
                    "RELEASE_VERSION": "1.4.3", "RELEASE_EXPIRES": "",
                    "APPROVED_MANIFEST_SHA256": "",
                    "GITHUB_OUTPUT": str(root / "outputs"),
                    "GITHUB_STEP_SUMMARY": str(root / "summary"),
                }
                with patch.object(remote, "REPO", str(origin)), patch.object(remote, "PUBLIC_KEY_SHA256", fingerprint), patch.object(remote.time, "time", return_value=now), patch.dict(os.environ, env):
                    preview = root / "preview"
                    preview.mkdir()
                    with patch.dict(os.environ, {"RUNNER_TEMP": str(preview)}):
                        remote.main()
                    package = preview / "ksd-package"
                    manifest = (package / "ksd-manifest.txt").read_bytes()
                    self.assertEqual((package / "ksd-main.lua").read_bytes(), new)
                    self.assertIn(b"sequence=16\n", manifest)
                    self.assertIn(("base_sha256=" + old_hash + "\n").encode(), manifest)
                    self.assertEqual(Path("ksd-main.lua").read_bytes(), old)
                    self.assertFalse((package / "ksd-manifest.sig").exists())
                    alternative = (package/"ksd-transitions"/("a"*64+".txt")).read_bytes()
                    self.assertEqual(metadata(alternative)["base_sha256"], "a"*64)
                    self.assertEqual(metadata(alternative)["sha256"], new_hash)
                    self.assertEqual(metadata(alternative)["sequence"], 16)
                    approved_transitions = set_digest({"a"*64: alternative})
                    approved = hashlib.sha256(manifest).hexdigest()
                    signing = root / "signing"
                    signing.mkdir()
                    with patch.dict(os.environ, {
                        "RUNNER_TEMP": str(signing), "RELEASE_EXPIRES": str(now + 30*86400),
                        "APPROVED_MANIFEST_SHA256": approved,
                        "APPROVED_TRANSITION_SHA256": approved_transitions,
                    }):
                        remote.main()
                    self.assertEqual((signing / "ksd-package" / "ksd-manifest.txt").read_bytes(), manifest)
                    self.assertEqual((signing/"ksd-package"/"ksd-transitions"/("a"*64+".txt")).read_bytes(), alternative)
                    with patch.dict(os.environ, {"APPROVED_MANIFEST_SHA256": approved,
                                                  "APPROVED_TRANSITION_SHA256": "0"*64}):
                        with self.assertRaisesRegex(ValueError, "approved transition set changed"):
                            remote.main()
                    with patch.dict(os.environ, {"PAYLOAD_SHA256": "0"*64}):
                        with self.assertRaisesRegex(ValueError, "candidate digest"):
                            remote.main()
                    with patch.dict(os.environ, {"APPROVED_MANIFEST_SHA256": "0"*64}):
                        with self.assertRaisesRegex(ValueError, "approved manifest changed"):
                            remote.main()
                    with patch.dict(os.environ, {"GITHUB_REF": "refs/heads/candidate"}):
                        with self.assertRaisesRegex(ValueError, "only main"):
                            remote.main()
            finally:
                os.chdir(original_dir)


if __name__ == "__main__":
    unittest.main()

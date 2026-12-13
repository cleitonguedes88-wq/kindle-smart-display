"""Build and exercise exactly the standalone physical lock probe in host CI."""
from pathlib import Path
import hashlib
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
candidate = (b"local Lock=(function()\n" +
             (root / "native_lock.lua").read_bytes() +
             b"end)()\n" +
             (root / "lock_probe/probe_tail.lua").read_bytes())
expected = "0239f05979b3fe833a7caa5586f728cc47fe4ca43e38f45bf6e02ac002721cc2"
assert hashlib.sha256(candidate).hexdigest() == expected, "probe identity mismatch"
with tempfile.TemporaryDirectory(prefix="ksd-lock-probe.", dir="/tmp") as tmp:
    path = Path(tmp) / "ksd_teste_bloqueio.lua"
    path.write_bytes(candidate)
    subprocess.run(["luajit", path.name], cwd=tmp, check=True, timeout=15)
    assert not (Path(tmp) / "ksd-lock-test-only").exists()
    assert path.read_bytes() == candidate
    subprocess.run(["luajit", path.name], cwd=tmp, check=True, timeout=15)
    assert not (Path(tmp) / "ksd-lock-test-only").exists()
    # A pre-existing directory is never reused or cleaned by the probe.
    scratch = Path(tmp) / "ksd-lock-test-only"
    scratch.mkdir()
    sentinel = scratch / "sentinel.txt"
    sentinel.write_bytes(b"DO NOT TOUCH")
    r = subprocess.run(["luajit", path.name], cwd=tmp, timeout=15, capture_output=True)
    assert r.returncode != 0 and sentinel.read_bytes() == b"DO NOT TOUCH"
print("OK: exact physical lock probe, two complete host runs and pre-existing scratch rejection")

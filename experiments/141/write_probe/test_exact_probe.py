"""Host-only exact composition test of the physical write probe."""
from pathlib import Path
import hashlib
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
candidate = (b"local Lock=(function()\n" +
             (root / "native_lock.lua").read_bytes() +
             b"end)()\nlocal Put=(function()\n" +
             (root / "durable_put.lua").read_bytes() +
             b"end)()\n" +
             (root / "write_probe/probe_tail.lua").read_bytes())
expected = "4ed12e0e2e294168d8f71259914d69ae0d41ffbbae6e2f8ca1f2102e83bf7eaa"
assert hashlib.sha256(candidate).hexdigest() == expected, "probe identity mismatch"
with tempfile.TemporaryDirectory(prefix="ksd-write-probe.", dir="/tmp") as tmp:
    path = Path(tmp) / "ksd_teste_gravacao.lua"
    path.write_bytes(candidate)
    scratch = Path(tmp) / "ksd-write-test-only"
    for _ in range(2):
        subprocess.run(["luajit", path.name], cwd=tmp, check=True, timeout=20)
        assert not scratch.exists()
        assert path.read_bytes() == candidate
    scratch.mkdir()
    sentinel = scratch / "sentinel.txt"
    sentinel.write_bytes(b"DO NOT TOUCH")
    r = subprocess.run(["luajit", path.name], cwd=tmp, timeout=20, capture_output=True)
    assert r.returncode != 0 and sentinel.read_bytes() == b"DO NOT TOUCH"
print("OK: exact physical write probe: two complete runs, seven checks each, pre-existing scratch preserved")

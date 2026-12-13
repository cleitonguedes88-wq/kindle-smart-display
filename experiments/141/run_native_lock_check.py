"""Host-only test of real interprocess flock and release on exit."""
from pathlib import Path
import subprocess
import tempfile
import time

with tempfile.TemporaryDirectory(prefix="ksd-native-lock-") as tmp:
    path = Path(tmp) / "lock"
    path.write_bytes(b"sentinel")
    subprocess.run(["luajit", "experiments/141/test_native_lock.lua", str(path)], check=True, timeout=10)
    assert path.read_bytes() == b"sentinel"
    hold = Path(tmp) / "hold.lua"
    ready = Path(tmp) / "ready"
    hold.write_text('local M=dofile("experiments/141/native_lock.lua");local l=M.new(arg[1],require("lfs"));assert(l.acquire());local f=assert(io.open(arg[2],"w"));f:write("ready");f:close();local t=os.time()+20;while os.time()<t do end')
    child = subprocess.Popen(["luajit", str(hold), str(path), str(ready)])
    try:
        for _ in range(100):
            if ready.exists():
                break
            if child.poll() is not None:
                raise RuntimeError("child exited")
            time.sleep(.02)
        else:
            raise RuntimeError("child not ready")
        subprocess.run(["luajit", "experiments/141/test_native_lock.lua", str(path), "blocked"], check=True, timeout=10)
    finally:
        child.terminate()
        child.wait(timeout=5)
    subprocess.run(["luajit", "experiments/141/test_native_lock.lua", str(path), "available"], check=True, timeout=10)
    assert path.read_bytes() == b"sentinel"
    print("OK: native lock: independent processes exclude each other; release on exit; sentinel unchanged")

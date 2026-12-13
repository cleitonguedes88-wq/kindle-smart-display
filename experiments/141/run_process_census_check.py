"""Spawn only a disposable host test process; never signal a device process."""
import subprocess
import tempfile
import time
from pathlib import Path

with tempfile.TemporaryDirectory(prefix="ksd-proc-") as d:
    f = Path(d)/"hold.lua"
    ready = Path(d)/"ready"
    f.write_text('local f=assert(io.open(arg[1],"w")); f:write("ready"); f:close(); local t=os.time()+20; while os.time()<t do end\n')
    child = subprocess.Popen(["luajit", str(f), str(ready)])
    try:
        for _ in range(100):
            if ready.exists():
                break
            if child.poll() is not None:
                raise RuntimeError("test child exited")
            time.sleep(0.02)
        else:
            raise RuntimeError("test child not ready")
        subprocess.run(["luajit", "experiments/141/test_real_process_census.lua",
                        str(child.pid)], check=True, timeout=10)
    finally:
        child.terminate()
        child.wait(timeout=5)

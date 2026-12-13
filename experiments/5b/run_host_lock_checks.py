"""Real host kernel contention and forced-process-exit test, not Kindle."""
import fcntl
import pathlib
import subprocess
import tempfile

SCRIPT = "experiments/5b/test_exclusive_guard.lua"

def command(mode, path):
    return ["luajit", SCRIPT, mode, str(path)]

with tempfile.TemporaryDirectory() as tmp:
    path = pathlib.Path(tmp) / "updater.lock"
    subprocess.run(command("guard", path), check=True, timeout=10)
    with path.open("rb") as holder:
        fcntl.flock(holder, fcntl.LOCK_EX | fcntl.LOCK_NB)
        assert subprocess.run(command("try", path), timeout=10).returncode == 2
    subprocess.run(command("try", path), check=True, timeout=10)
    child = subprocess.Popen(command("hold", path), stdin=subprocess.PIPE,
                             stdout=subprocess.PIPE, text=True)
    try:
        # Child announces only after acquiring the real kernel lock.
        import select
        assert select.select([child.stdout], [], [], 5)[0]
        assert child.stdout.readline() == "held\n"
        assert subprocess.run(command("try", path), timeout=10).returncode == 2
    finally:
        child.kill()
        child.wait(timeout=5)
        child.stdin.close()
        child.stdout.close()
    subprocess.run(command("try", path), check=True, timeout=10)
    assert path.exists(), "lock inode must persist"
    link = pathlib.Path(tmp) / "link.lock"
    link.symlink_to(path)
    assert subprocess.run(command("try", link), timeout=10).returncode == 2
print("OK host flock: separate-process contention, forced exit, reacquire, symlink rejection")

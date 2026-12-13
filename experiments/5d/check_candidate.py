import pathlib
import subprocess
import tempfile

ROOT = pathlib.Path.cwd()
source = ROOT / "ksd-main.lua"
before = source.read_bytes()
with tempfile.TemporaryDirectory() as tmp:
    path = pathlib.Path(tmp) / "ksd-main.lua"
    path.write_bytes(before)
    subprocess.run(["patch", "--batch", "--forward", "--fuzz=0", "-p1",
                    "-i", str(ROOT / "experiments/5d/preferences.patch")],
                   cwd=tmp, check=True)
    subprocess.run(["luajit", "-b", str(path), str(path.with_suffix(".luac"))], check=True)
    code = path.read_text()
    start = code.index("local function defaultPreferences()")
    end = code.index("-- The panel uses percentages;", start)
    harness = pathlib.Path(tmp) / "test.lua"
    harness.write_text((ROOT / "experiments/5d/preferences_test_prelude.lua").read_text()
                       + code[start:end]
                       + (ROOT / "experiments/5d/test_preferences.lua").read_text())
    subprocess.run(["luajit", str(harness)], check=True)
assert source.read_bytes() == before

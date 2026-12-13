"""Build the experimental candidate without touching the stable source."""
import pathlib
import subprocess
import tempfile
import hashlib

ROOT = pathlib.Path.cwd()
source = ROOT / "ksd-main.lua"
before = source.read_bytes()
with tempfile.TemporaryDirectory() as tmp:
    path = pathlib.Path(tmp) / "ksd-main.lua"
    path.write_bytes(before)
    for name in ("identity-refresh.patch", "recover-ip.patch", "scene-safety.patch", "scan-safety.patch", "confirm-ip.patch"):
        subprocess.run(["patch", "--batch", "--forward", "--fuzz=0", "-p1",
                        "-i", str(ROOT / "experiments/5c" / name)],
                       cwd=tmp, check=True)
    candidate = path.read_text()
    subprocess.run(["luajit", "-b", str(path), str(path.with_suffix(".luac"))],
                   check=True)
    start = candidate.index("local function privateMagicIP(")
    end = candidate.index("local function decodeMagicState(", start)
    mac_start = candidate.index("local function magicMAC(")
    mac_end = candidate.index("local function magicEntry(", mac_start)
    helper_start = candidate.index("local function magicIPCandidate(")
    helper_end = candidate.index("function DigitalClock:_locateMagicIP(", helper_start)
    script = (candidate[start:end] + candidate[mac_start:mac_end] +
              candidate[helper_start:helper_end] +
              (ROOT / "experiments/5c/test_recover_ip.lua").read_text())
    harness = pathlib.Path(tmp) / "test.lua"
    harness.write_text(script)
    subprocess.run(["luajit", str(harness)], check=True)
    scene_start = candidate.index("function DigitalClock:_applyMagicScene(index)")
    scene_end = candidate.index("function DigitalClock:_showMagicSceneDialog(index)", scene_start)
    harness.write_text((ROOT / "experiments/5c/scene_test_prelude.lua").read_text()
                       + candidate[scene_start:scene_end]
                       + (ROOT / "experiments/5c/test_scene.lua").read_text())
    subprocess.run(["luajit", str(harness)], check=True)
    scan_start = candidate.index("function DigitalClock:_startMagicTCPScan()")
    scan_end = candidate.index("function DigitalClock:_startMagicScan()", scan_start)
    harness.write_text((ROOT / "experiments/5c/scan_test_prelude.lua").read_text()
                       + candidate[scan_start:scan_end]
                       + (ROOT / "experiments/5c/test_scan.lua").read_text())
    subprocess.run(["luajit", str(harness)], check=True)
    locate_end = candidate.index("local function sendMagicPower(", helper_end)
    harness.write_text((ROOT / "experiments/5c/confirm_test_prelude.lua").read_text()
                       + candidate[start:end] + candidate[mac_start:mac_end]
                       + candidate[helper_start:locate_end]
                       + (ROOT / "experiments/5c/test_confirm_ip.lua").read_text())
    subprocess.run(["luajit", str(harness)], check=True)
    print("Candidate SHA256:", hashlib.sha256(path.read_bytes()).hexdigest())
assert source.read_bytes() == before

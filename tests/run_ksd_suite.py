"""Run the complete KSD suite: current product and frozen published history.

The historical payloads are recovered from immutable Git commits, not from
main, and verified against fixed SHA-256 digests and their original RSA manifests.
Offline development may use exact copies via --fixtures-dir.
"""
import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
REFERENCES = "{\n  \"ksd-main-v172.lua\": {\n    \"commit\": \"cc64f3c1c17a3533b12dc3f960834e360b4683d5\",\n    \"version\": \"1.7.2\",\n    \"sha256\": \"23173dce7af1f91f7126b8bb7ce3336865e5b4a446839a938de1a50d60c6a679\",\n    \"size\": 167673\n  },\n  \"ksd-main-v193.lua\": {\n    \"commit\": \"13efdea9cce363b4c9c8aa912ea445468c8f5ed4\",\n    \"version\": \"1.9.3\",\n    \"sha256\": \"557cdf85a97843a958b6f13b90072c3a6e223bceefe73a11055301ba18555718\",\n    \"size\": 203727\n  },\n  \"ksd-main-v195.lua\": {\n    \"commit\": \"a2af498cdf0b283287e0294db19c3d9e1afda814\",\n    \"version\": \"1.9.5\",\n    \"sha256\": \"3a791114fb069eaa6ab25f828fdc3319acba78172ba5b34283bb446cdaf14eba\",\n    \"size\": 216401\n  },\n  \"ksd-main-v1101.lua\": {\n    \"commit\": \"cf0ec4152c9e02c8618c2643bebcf6b72920c934\",\n    \"version\": \"1.10.1\",\n    \"sha256\": \"87682baa4451d55aa82f2b1bc20085492f23f307387b0c41a71d18947db96171\",\n    \"size\": 236763\n  },\n  \"ksd-main-v1102.lua\": {\n    \"commit\": \"da35010306254acc39f82472b8cc6456603cf9dc\",\n    \"version\": \"1.10.2\",\n    \"sha256\": \"eeeb0829fef87db41e076dcbcf6f13b0ab24c5ead9241b67acecbf4ebda3de2c\",\n    \"size\": 240370\n  },\n  \"ksd-main-v1103.lua\": {\n    \"commit\": \"841cb3c792df9058ea84f604743ffd16d8f8c51b\",\n    \"version\": \"1.10.3\",\n    \"sha256\": \"e271d7b9f8a3a6f7e555773205d6a8cf5c5243d34df551bdd3e6d2d6b72b4571\",\n    \"size\": 294145\n  },\n  \"ksd-main-v1105.lua\": {\n    \"commit\": \"ffa401cd6f05cbc1e8f7df181ef6cfc62acc3ce8\",\n    \"version\": \"1.10.5\",\n    \"sha256\": \"a140fdb786dc6634543bcc0dcfdec9e390ec94969eef1893bc67dbf44c46e0e3\",\n    \"size\": 293383\n  },\n  \"ksd-main-v1106.lua\": {\n    \"commit\": \"f2bd667b01b5b26537addb095dbdf062870bcd3e\",\n    \"version\": \"1.10.6\",\n    \"sha256\": \"9049337aa8e9e9cc8b90be1eb9d341ce8ca62e5cfb8b058529ae292fcb8b0317\",\n    \"size\": 293944\n  },\n  \"ksd-main-v1107.lua\": {\n    \"commit\": \"1cfb4642015feba74e59155bb54a3298e6bc973f\",\n    \"version\": \"1.10.7\",\n    \"sha256\": \"6bfc7a4f020fab1651ee298f47ea21218c9f1988db9fce402615f8af619f85a3\",\n    \"size\": 296647\n  },\n  \"ksd-main-v1108.lua\": {\n    \"commit\": \"2dc44df8996eda330ba5ce0f2c7f3075ffb7ec4e\",\n    \"version\": \"1.10.8\",\n    \"sha256\": \"362880a56ee20504963546a05905c3e3fa59d69058b916a930eb91f044d9fad0\",\n    \"size\": 296884\n  },\n  \"ksd-main-v1109.lua\": {\n    \"commit\": \"39391a52fb694ea8bc707c3df8a2e1ecce654a5b\",\n    \"version\": \"1.10.9\",\n    \"sha256\": \"6d106a34cbdfc5b6870d23294da042ee06ffce7a07fd3ee00b13c5947682cf11\",\n    \"size\": 301704\n  },\n  \"ksd-main-v11010.lua\": {\n    \"commit\": \"f6221496cdf1a2c4e2a1f450d4b048ffa6fc3ae1\",\n    \"version\": \"1.10.10\",\n    \"sha256\": \"021ba62ed27d8e5c504d9c62c1431c030e77b31b5f954535b955d843521b33c8\",\n    \"size\": 302565\n  },\n  \"ksd-main-v11011.lua\": {\n    \"commit\": \"edce61b343cd84a0810f08cdde78fc79b2058b0d\",\n    \"version\": \"1.10.11\",\n    \"sha256\": \"d8e69da633272f129a6451ea7d16e1a967254b9abc4a11f9219daa666137e715\",\n    \"size\": 307391\n  },\n  \"ksd-main-v11012.lua\": {\n    \"commit\": \"1713df949811e00a3d61038475fb4d835bc2b747\",\n    \"version\": \"1.10.12\",\n    \"sha256\": \"d1ae14c35a8f8ac250b465a823083d178c91140cef005d5552acd6e38e36b7aa\",\n    \"size\": 316335\n  }\n}"  # JSON encoded for readability
REQUIRED = ["test_current_v11010_weekly_weather.py","test_current_v1108_contrast.py","test_current_v1109_daily_weather.py","test_v1100_themes.py","test_v11010_manual_weather.py","test_v11010_timed_refresh.py","test_v11010_weekly_weather.py","test_v11011_devices.py","test_v11011_timed_refresh.py","test_v11011_wol_transport.py","test_v11012_auto_light.py","test_v11012_devices_regression.py","test_v11012_settings_preview.py","test_v11012_themes.py","test_v11012_timed_refresh.py","test_v11013_festive.py","test_v11014_calendar.py","test_v11015_festive.py","test_v11018_lighting_recovery.py","test_v11019_ota_stage2a.py","test_v11019_ota_transaction.py","test_v11020_ota_native_storage.py","test_v11020_ota_transitions.py","test_v11021_ota_recovery.py","test_v11021_ota_process_interruption.py","test_v11022_climate_continuity.py","test_v11023_magic_continuity.py","test_v11024_preferences_continuity.py","test_v11025_wol_continuity.py","test_v11026_light_continuity.py","test_v11027_festive_packing.py","test_v11028_painter_resources.py","test_v11029_status_probes.py","test_v11030_icon_rendering.py","test_v1101_editorial.py","test_v1102_classic_clock.py","test_v1103_clock.py","test_v1103_maintenance.py","test_v1103_visual_parity.py","test_v1105_group_power.py","test_v1106_classic_lighting.py","test_v1107_classic_reference.py","test_v1108_contrast.py","test_v1109_daily_weather.py","test_v1109_manual_weather.py","test_v171_read_refresh.py","test_v172_clock_mask.py","test_v173_clock_layout.py","test_v174_visual_stability.py","test_v180_auto_light.py","test_v190_wol.py","test_v193_stability.py","test_v194_profile.py","test_v195_timed_refresh.py","test_v196_renderer_reuse.py"]
REPOSITORY = "https://github.com/cleitonguedes88-wq/kindle-smart-display.git"

def run_cmd(args, **kwargs):
    return subprocess.check_output(args, cwd=ROOT, timeout=120, **kwargs)

def fixtures(root, offline):
    refs = json.loads(REFERENCES)
    if not offline:
        commits = [entry["commit"] for entry in refs.values()]
        # Fetch all immutable signed releases in one request. Never switch HEAD.
        subprocess.run(["git", "fetch", "--no-tags", "--depth=1", REPOSITORY, *commits],
                       cwd=ROOT, check=True, timeout=240)
    for filename, info in refs.items():
        if offline:
            payload = (offline / filename).read_bytes()
        else:
            ref = info["commit"]
            def get(path):
                return run_cmd(["git", "show", ref + ":" + path])
            payload = get("ksd-main.lua")
            manifest = get("ksd-manifest.txt")
            signature = get("ksd-manifest.sig")
            meta = dict(line.split("=", 1) for line in manifest.decode().splitlines()[1:])
            if (meta.get("version"), meta.get("sha256"), meta.get("size")) != (
                    info["version"], info["sha256"], str(info["size"])):
                raise RuntimeError("Unexpected historical manifest: " + filename)
            with tempfile.TemporaryDirectory() as tmp:
                m, sig = Path(tmp) / "manifest", Path(tmp) / "signature"
                m.write_bytes(manifest); sig.write_bytes(signature)
                run_cmd(["openssl", "dgst", "-sha256", "-verify", str(ROOT/"ksd_public.pem"),
                         "-signature", str(sig), str(m)])
        if len(payload) != info["size"] or hashlib.sha256(payload).hexdigest() != info["sha256"]:
            raise RuntimeError("Historical fixture digest mismatch: " + filename)
        (root / filename).write_bytes(payload)
    print(f"Historical payloads verified: {len(refs)}", flush=True)

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--fixtures-dir", type=Path, help="Offline copies, verified against published digests")
    parser.add_argument("--require-luajit", action="store_true")
    args = parser.parse_args()
    if args.require_luajit and not shutil.which("luajit"):
        raise SystemExit("LuaJIT is required in CI")
    tests = ROOT/"tests"
    names = sorted({p.name for pattern in ("test_v*.py", "test_current_*.py") for p in tests.glob(pattern)})
    if not set(REQUIRED).issubset(names):
        raise SystemExit("Missing required tests: " + ", ".join(sorted(set(REQUIRED)-set(names))))
    with tempfile.TemporaryDirectory(prefix="ksd-regression-") as tmp:
        root = Path(tmp)
        shutil.copytree(tests, root/"tests")
        shutil.copyfile(ROOT/"ksd-main.lua", root/"ksd-main.lua")
        fixtures(root, args.fixtures_dir)
        def execute(name):
            env = dict(os.environ, TZ="America/Sao_Paulo")
            # Use deterministic simulated metrics, not externally supplied traces.
            for key in list(env):
                if key.startswith("KSD_"):
                    env.pop(key)
            p = subprocess.run([sys.executable, str(root/"tests"/name)], cwd=root,
                               env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                               text=True, timeout=75)
            return name, p.returncode, p.stdout
        with ThreadPoolExecutor(max_workers=4) as pool:
            results = list(pool.map(execute, names))
        passed = 0
        for name, rc, out in results:
            print(f"{'PASS' if rc == 0 else 'FAIL'} {name}", flush=True)
            print(out, end="" if out.endswith("\n") else "\n", flush=True)
            passed += rc == 0
        print(f"KSD suite: {passed}/{len(results)} passed", flush=True)
        return 0 if passed == len(results) else 1

if __name__ == "__main__":
    sys.exit(main())


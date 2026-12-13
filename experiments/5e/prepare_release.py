"""Prepare V1.4.0 locally in an isolated directory; never sign or publish."""
import argparse
import hashlib
import pathlib
import subprocess
import sys
import tempfile
import time

ROOT = pathlib.Path.cwd()
sys.path.insert(0, str(ROOT / "tests"))
from validate_ota_manifest import (parse_manifest, check_payload,
    check_progression, check_device_eligibility, validate)

BASE = "d414a81f6dd5a5b46f44c64c4c41a6a1ff6095ff4facb8270354d9cad4a71eb2"
INTEGRATED = "e4920b6a9742025d8783f16ed162f269dd21f81cbf230343b9ca4a0be574c45b"
KEY = "536aa1a565affa090a0df1483f1051363bf9c3dcbdecbac517f82bb1dc29eaa9"
NAME = "ksd-manifest.txt"

def digest(b):
    return hashlib.sha256(b).hexdigest()

def run(*args, **kwargs):
    return subprocess.run(args, check=True, **kwargs)

def replace_once(data, old, new):
    assert data.count(old) == 1
    return data.replace(old, new, 1)

def reject(fn):
    try:
        fn()
    except ValueError:
        return
    raise AssertionError("invalid candidate accepted")

def main():
    parser = argparse.ArgumentParser(description="Prepare unsigned OTA files only")
    parser.add_argument("--export-dir", type=pathlib.Path)
    args = parser.parse_args()
    now = int(time.time())
    stable = (ROOT / "ksd-main.lua").read_bytes()
    baseline = (ROOT / NAME).read_bytes()
    assert digest(stable) == BASE
    public = ROOT / "ksd_public.pem"
    der = run("openssl", "pkey", "-pubin", "-in", str(public), "-outform", "DER",
              stdout=subprocess.PIPE).stdout
    assert digest(der) == KEY
    run("openssl", "dgst", "-sha256", "-verify", str(public), "-signature",
        "ksd-manifest.sig", NAME)
    fields = parse_manifest(baseline, NAME, now)
    check_payload(fields, stable)
    assert fields["sequence"] == 12 and fields["version"] == "1.3.0"
    # Abort on any change to the actual published baseline.
    run("git", "fetch", "--depth=1",
        "https://github.com/cleitonguedes88-wq/kindle-smart-display.git", "refs/heads/main")
    assert run("git", "rev-parse", "FETCH_HEAD", text=True,
               stdout=subprocess.PIPE).stdout.strip() == "34e96bf3df7064215f7a9c6e8ded583d040bef12"
    candidate = (ROOT / "experiments/5e/UNSIGNED-candidate.lua").read_bytes()
    assert digest(candidate) == INTEGRATED
    payload = replace_once(candidate, b'text("5E teste",', b'text("V1.4.0",')
    payload = replace_once(payload, b"experimento 5E (NAO PUBLICAR; base V1.3.0).",
                          b"V1.4.0 (base V1.3.0).")
    expires = now + 30 * 86400
    manifest = (f"KSD-OTA-RELEASE-V1\nproject=kindle-smart-display\nchannel=stable\n"
                f"sequence=13\nversion=1.4.0\nexpires={expires}\nsize={len(payload)}\n"
                f"sha256={digest(payload)}\nbase_sha256={BASE}\npayload=ksd-main.lua\n").encode("ascii")
    with tempfile.TemporaryDirectory() as td:
        tmp = pathlib.Path(td)
        (tmp / "ksd-main.lua").write_bytes(payload)
        (tmp / NAME).write_bytes(manifest)
        for name in ("ota-4b-manifest.txt", "ota-4b-payload.txt",
                     "ota-4d-manifest.txt", "ota-4d-main.lua"):
            (tmp / name).write_bytes((ROOT / name).read_bytes())
        run("luajit", "-b", str(tmp / "ksd-main.lua"), str(tmp / "candidate.luac"))
        validate(tmp, baseline, now)
        new = check_progression(manifest, baseline, now)
        check_device_eligibility(new, 12, BASE)
        reject(lambda: check_device_eligibility(new, 13, BASE))
        reject(lambda: check_device_eligibility(new, 12, "0"*64))
        reject(lambda: check_device_eligibility(new, 12, BASE, pending=new["sha256"]))
        reject(lambda: check_payload(new, payload+b"x"))
        reject(lambda: parse_manifest(manifest, NAME, expires))
        print("OK: V1.4.0 draft metadata and eligibility; 5 rejection checks")
        assert not (tmp / "ksd-manifest.sig").exists()
    print("UNSIGNED draft payload SHA256:", digest(payload))
    print("UNSIGNED draft payload bytes:", len(payload))
    print("Draft sequence: 13; version: 1.4.0; expiry to regenerate before signing")
    assert (ROOT / "ksd-main.lua").read_bytes() == stable
    assert (ROOT / NAME).read_bytes() == baseline
    if args.export_dir is not None:
        out = args.export_dir.resolve()
        if out == ROOT or ROOT in out.parents:
            raise ValueError("Export must be outside the repository")
        out.mkdir(parents=False, exist_ok=False)
        (out / "ksd-main.lua").write_bytes(payload)
        (out / NAME).write_bytes(manifest)
        assert digest((out / "ksd-main.lua").read_bytes()) == "6f95bb47ba2873f3b3d2cda3e0027b3933c1c5de991c2669aa8dfe98d5d6c625"
        assert sorted(x.name for x in out.iterdir()) == ["ksd-main.lua", NAME]
        print("Unsigned manifest SHA256:", digest(manifest))
        print("Unsigned manifest expiry UTC epoch:", expires)

if __name__ == "__main__":
    main()

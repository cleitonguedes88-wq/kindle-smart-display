"""Build a non-release preview from the pinned V1.4.0 display.
No manifest, signature, version bump, device paths or publication.
Only replaces the existing direct-load button block. Output must not exist.
"""
from hashlib import sha256
from pathlib import Path
import argparse
BASE = "6f95bb47ba2873f3b3d2cda3e0027b3933c1c5de991c2669aa8dfe98d5d6c625"
HERE = Path(__file__).resolve().parent

def build(source, output):
    raw = source.read_bytes()
    if sha256(raw).hexdigest() != BASE:
        raise ValueError("wrong stable base")
    old = (HERE / "legacy_button.lua.txt").read_bytes()
    new = (HERE / "guarded_button.lua.txt").read_bytes()
    if raw.count(old) != 1 or raw.count(b"ksd_ota_validacao.koplugin/service.lua") != 1:
        raise ValueError("unexpected direct loader")
    candidate = raw.replace(old, new, 1)
    if b"ksd_ota_validacao.koplugin/service.lua" in candidate:
        raise ValueError("direct service loader remains")
    with output.open("xb") as f:
        f.write(candidate)
    return sha256(candidate).hexdigest()

if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("source", type=Path)
    p.add_argument("output", type=Path)
    a=p.parse_args()
    print(build(a.source,a.output))

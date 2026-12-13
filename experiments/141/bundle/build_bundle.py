"""Compose a non-release display preview with an inert embedded migration core.

No device access, version bump, signing or publication. The core is lazy:
no FFI modules, service execution, network or writes at display startup.
The button opens a restricted migration interface; replacement stays blocked.
"""
import argparse
import hashlib
import re
from pathlib import Path

HERE = Path(__file__).resolve().parents[1]
BASE = "6f95bb47ba2873f3b3d2cda3e0027b3933c1c5de991c2669aa8dfe98d5d6c625"
SERVICE = "3d68e7ea58e236abf781b439bedc8d72e67fd280a79aa4f98c4244c03a5846c3"
MODULES = (
    ("Lock", "native_lock.lua"),
    ("Provision", "provision_lock.lua"),
    ("Put", "durable_put.lua"),
    ("Files", "file_ports.lua"),
    ("Paths", "runtime_paths.lua"),
    ("Auth", "historical_lua.lua"),
    ("Gate", "boot_gate.lua"),
    ("Orchestrator", "transition_orchestrator.lua"),
    ("Adapter", "integrated_adapter.lua"),
)
DEPENDENCIES = {path: name for name, path in MODULES}

def digest(data):
    return hashlib.sha256(data).hexdigest()

def lua_bytes(data):
    # Lua long strings normalize line endings and discard an immediate LF.
    # Reject data for which the generated literal would not be byte-exact.
    if not data or b"\r" in data or data.startswith(b"\n") or b"\x00" in data:
        raise ValueError("unsupported source bytes")
    n = 0
    while True:
        equals = b"=" * n
        closing = b"]" + equals + b"]"
        if (data + closing).find(closing) == len(data):
            return b"[" + equals + b"[" + data + b"]" + equals + b"]"
        n += 1

def extract_crypto(service):
    # Extract only the pinned public key and primitive, not service startup,
    # network downloader, UI, package cache or any device mutation.
    a = service.index(b"local function unhex(s)")
    b = service.index(b"local base=", a)
    c = service.index(b"local function cryptoTest(", b)
    d = service.index(b"-- Only these exact HTTPS", c)
    return service[a:b] + service[c:d]

def core(service, crypto):
    parts = [b"local function ksd141EmbeddedCore()\n"]
    available = set()
    for name, path in MODULES:
        source = (HERE / path).read_bytes()
        def replace(match):
            local, dep = (x.decode("ascii") for x in match.groups())
            expected = DEPENDENCIES.get(dep)
            if expected not in available or local.lower() != expected.lower():
                raise ValueError("unexpected module dependency: " + dep)
            # The dependency already exists in the enclosing lexical scope.
            return b"" if local == expected else b"local " + local.encode() + b"=" + expected.encode() + b"\n"
        source = re.sub(rb'^local (\w+)=dofile\("experiments/141/([^"]+)"\)\n', replace, source, flags=re.M)
        if b"dofile(" in source or b'experiments/141/' in source:
            raise ValueError("runtime development path: " + path)
        parts.extend((b"local " + name.encode() + b"=(function()\n", source, b"\nend)()\n"))
        available.add(name)
    parts.extend((crypto, b"\nlocal bytes=", lua_bytes(service),
                  b"\nreturn Adapter,bytes,cryptoTest\nend\n"))
    return b"".join(parts)

def preview(display, embedded):
    if digest(display) != BASE:
        raise ValueError("stable base mismatch")
    old = (HERE / "display_guard/legacy_button.lua.txt").read_bytes()
    guard = b"            ksd141PreviewAction(UIManager,InfoMessage,G_reader_settings)\n            return true\n"
    if display.count(old) != 1 or display.count(b"ksd_ota_validacao.koplugin/service.lua") != 1:
        raise ValueError("unexpected display loader")
    body = display.replace(old, guard, 1)
    # A single dormant function is prefixed; do not call it on startup.
    return embedded + b"\n" + (HERE / "bundle/preview_action.lua").read_bytes() + b"\n" + body

def build(display, service, output):
    base, candidate = display.read_bytes(), service.read_bytes()
    if digest(candidate) != SERVICE:
        raise ValueError("unsigned service identity mismatch")
    embedded = core(candidate, extract_crypto(candidate))
    data = preview(base, embedded)
    if len(data) > 1024*1024:
        raise ValueError("display size exceeds OTA bound")
    with output.open("xb") as f:
        f.write(data)
    return digest(data)

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("display", "service", "output"):
        parser.add_argument(name, type=Path)
    a = parser.parse_args()
    print(build(a.display,a.service,a.output))

"""Compile assembly with real pinned stable display, synthetic service.

The production candidate source is owner-local; do not bypass its pin in
the CLI. This host-only test calls the internal composition helpers.
"""
import importlib.util
from pathlib import Path
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("build_bundle", HERE/"build_bundle.py")
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
fixture = b"return {} -- synthetic service [=[nested]=] and ]]\n"
crypto = b"local function cryptoTest() error('fixture crypto must not be invoked') end\n"
embedded = m.core(fixture, crypto)
stable = Path("ksd-main.lua")
with tempfile.TemporaryDirectory(prefix="ksd-bundle-") as tmp:
    tmp = Path(tmp)
    bundle = tmp/"core.lua"
    # Execute only the lazy factory on host, not the display, not the service,
    # not any adapter entry point. Check the exact reconstructed string.
    bundle.write_bytes(embedded + b"\nlocal adapter,bytes,crypto=ksd141EmbeddedCore()\nassert(type(adapter.kindle)=='function' and type(crypto)=='function')\nassert(bytes==" + m.lua_bytes(fixture) + b")\n")
    subprocess.run(["luajit", str(bundle)], check=True, timeout=10)
    preview = tmp/"preview.lua"
    preview.write_bytes(m.preview(stable.read_bytes(),embedded))
    check = tmp/"check.lua"
    check.write_text("assert(loadfile(arg[1]))\n")
    subprocess.run(["luajit",str(check),str(preview)],check=True,timeout=10)
    fake = tmp/"service.lua";fake.write_bytes(fixture)
    out = tmp/"must-not-exist.lua"
    try:
        m.build(stable,fake,out)
    except ValueError as exc:
        assert "identity" in str(exc)
    else:
        raise AssertionError("synthetic candidate accepted by builder")
    assert not out.exists()
print("OK: embedded migration core: lexical modules, exact byte string, full display syntax, fake service rejected")

"""Rebuild the standalone read-only compatibility probe; no device access."""
import argparse
from pathlib import Path
from zipfile import ZipFile
from hashlib import sha256

HERE = Path(__file__).resolve().parent
EXPECTED = "0a43118b05f3790928beef046b19257052ca427e08a7d65f898f8bb6e3c09bc6"

def build(source, output):
    with ZipFile(source) as z:
        member = "ksd_ota_validacao.koplugin/service.lua"
        entries = [i for i in z.infolist() if i.filename == member]
        if len(entries) != 1 or entries[0].file_size != 15925:
            raise ValueError("unexpected ZIP member")
        s = z.read(entries[0])
    if sha256(s).hexdigest() != "4eab746cf8040714864674cca6f6fd0748340e77d3a6c3971c83e8628132a993":
        raise ValueError("wrong source hash")
    s = s.decode()
    a=s.index("local function unhex")
    b=s.index("local base=",a)
    c=s.index("local function cryptoTest",b)
    d=s.index("-- Only these exact HTTPS",c)
    header = "-- Execute only from the installed KOReader directory with its LuaJIT.\n-- The following cryptographic primitive is copied verbatim from OTA 5.\n"
    data = ((HERE/"probe_body.lua").read_text() + header + s[a:b] + s[c:d] + "\n" + (HERE/"probe_wrapper.lua").read_text()).encode()
    if sha256(data).hexdigest() != EXPECTED:
        raise ValueError("unexpected probe hash")
    with output.open("xb") as f:
        f.write(data)
    return EXPECTED

if __name__ == "__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("source",type=Path)
    p.add_argument("output",type=Path)
    a=p.parse_args()
    print(build(a.source,a.output))

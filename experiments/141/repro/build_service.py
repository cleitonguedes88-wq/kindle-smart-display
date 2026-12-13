"""Build the pinned experimental service from the owner-supplied original ZIP.
No device access, signing, or publication. Output must not already exist.
"""
import argparse
import base64
import zlib
import hashlib
from pathlib import Path
import zipfile
import subprocess
import tempfile

ORIGINAL = '4eab746cf8040714864674cca6f6fd0748340e77d3a6c3971c83e8628132a993'
CANDIDATE = 'a6041927147be7fcb42a002f98e42ea03fa2aa80d1d4098292ed7624e3ffb35b'
PATCH = 'bd15b95e42844b3946fa9af9412d2398898b42d5d9c560010cbc6e09e1c915d7'
MEMBER = 'ksd_ota_validacao.koplugin/service.lua'

def check(data, expected):
    if hashlib.sha256(data).hexdigest() != expected:
        raise ValueError('SHA-256 mismatch')

def read_delta(patch_path):
    encoded = patch_path.read_bytes()
    if len(encoded) > 16384:
        raise ValueError('patch envelope too large')
    decoder = zlib.decompressobj()
    delta = decoder.decompress(base64.b64decode(encoded.strip(), validate=True), 16384)
    if not decoder.eof or decoder.unconsumed_tail or decoder.unused_data:
        raise ValueError('invalid patch envelope')
    check(delta, PATCH)
    return delta

def build(source, output, patch_path):
    if output.exists():
        raise ValueError('output already exists')
    with zipfile.ZipFile(source) as archive:
        entries = [i for i in archive.infolist() if i.filename == MEMBER]
        if len(entries) != 1 or entries[0].file_size != 15925:
            raise ValueError('unexpected source member')
        original = archive.read(entries[0])
    check(original, ORIGINAL)
    delta = read_delta(patch_path)
    check(delta, PATCH)
    with tempfile.TemporaryDirectory(prefix='ksd-repro-') as tmp:
        path = Path(tmp) / 'service.lua'
        path.write_bytes(original)
        subprocess.run(['patch', '--batch', '--forward', '--fuzz=0', str(path)], input=delta, check=True, timeout=10)
        candidate = path.read_bytes()
        check(candidate, CANDIDATE)
    with output.open('xb') as f:
        f.write(candidate)
    return CANDIDATE

if __name__ == '__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('source', type=Path)
    p.add_argument('output', type=Path)
    p.add_argument('--patch', type=Path, default=Path(__file__).with_name('service.patch.zlib.b64'))
    args=p.parse_args()
    print(build(args.source,args.output,args.patch))

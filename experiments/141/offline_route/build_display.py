"""Build unsigned ordinary V1.4.1 display for the offline-service route.
Do not publish before service migration and explicit approval. No service bytes
or migration code, no signature, no device access.
"""
import argparse
from pathlib import Path
from hashlib import sha256
BASE='6f95bb47ba2873f3b3d2cda3e0027b3933c1c5de991c2669aa8dfe98d5d6c625'
def build(source,guard_dir,output):
    raw=source.read_bytes()
    if sha256(raw).hexdigest()!=BASE:raise ValueError('wrong display base')
    old=(guard_dir/'legacy_button.lua.txt').read_bytes()
    new=(guard_dir/'guarded_button.lua.txt').read_bytes()
    if raw.count(old)!=1 or raw.count(b'V1.4.0')!=2:raise ValueError('unexpected display structure')
    result=raw.replace(old,new,1).replace(b'V1.4.0',b'V1.4.1')
    if b'ksd_ota_validacao.koplugin/service.lua' in result:raise ValueError('direct loader remains')
    with output.open('xb') as f:f.write(result)
    return sha256(result).hexdigest()
if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    for name in ('source','guard_dir','output'):p.add_argument(name,type=Path)
    a=p.parse_args();print(build(a.source,a.guard_dir,a.output))

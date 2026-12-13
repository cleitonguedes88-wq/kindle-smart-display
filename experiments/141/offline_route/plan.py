"""Read-only preflight for a one-time supervised offline OTA service migration.
Only the known V1.4.0 installation is supported. Never creates or writes files.
The audit cannot establish that KOReader is stopped or authorize installation.
"""
import argparse
import hashlib
import json
import stat
from pathlib import Path

DISPLAY='6f95bb47ba2873f3b3d2cda3e0027b3933c1c5de991c2669aa8dfe98d5d6c625'
BACKUP='d414a81f6dd5a5b46f44c64c4c41a6a1ff6095ff4facb8270354d9cad4a71eb2'
BASE='ec054a70f26dac9fb1e6ef7e86607c5de4f612f85dc69cd0ebf6701f80cb5287'
OLD='4eab746cf8040714864674cca6f6fd0748340e77d3a6c3971c83e8628132a993'
NEW='3d68e7ea58e236abf781b439bedc8d72e67fd280a79aa4f98c4244c03a5846c3'
MANIFEST='2a0411e8e468acad4db969943a659e55bca610fa941bb0c0ed3d2ac9908be6e9'
SIGNATURE='325adbdceb2a7c5ecac16b540b311c36bc72315a715f1843f12238e479dd1eca'
LOADER='4ce12346fbf25c7461c7d34860354ab48f7a52493a0372a043a5eaae6c188cfb'
META='714fbcae9f37b09a182df25b5eef682b46345ed36148823bd4f6c5c691f53cd1'
STATE=f'KSD-STATE-V1\nhighest=13\nactive={DISPLAY}\nbackup={BACKUP}\npending=-\n'.encode()
MAX=1048576

def require(ok,msg):
    if not ok: raise ValueError(msg)

def identity(b): return hashlib.sha256(b).hexdigest()

def safe_info(p,optional=False):
    try: s=p.lstat()
    except FileNotFoundError:
        if optional:return None
        raise ValueError('missing: '+str(p))
    require(not stat.S_ISLNK(s.st_mode) and not (getattr(s,'st_file_attributes',0)&0x400),'unsafe link or reparse point: '+str(p))
    return s

def read(p,limit=MAX):
    s=safe_info(p)
    require(stat.S_ISREG(s.st_mode) and s.st_nlink==1 and s.st_size<=limit,'unsafe file: '+str(p))
    with p.open('rb') as f: b=f.read(limit+1)
    require(len(b)==s.st_size and len(b)<=limit,'read changed: '+str(p))
    t=safe_info(p)
    require((s.st_dev,s.st_ino,s.st_size,s.st_mtime_ns)==(t.st_dev,t.st_ino,t.st_size,t.st_mtime_ns),'file changed: '+str(p))
    return b

def audit(root):
    root=Path(root).absolute()
    require('..' not in root.parts,'noncanonical root')
    state=root/'settings/ksd-ota-release-v1'
    svc=root/'plugins/ksd_ota_validacao.koplugin'
    display=root/'plugins/digitalclock.koplugin/main.lua'
    for p in [*reversed(root.parents),root,root/'settings',state,root/'plugins',svc,display.parent]:
        require(stat.S_ISDIR(safe_info(p).st_mode),'unsafe directory: '+str(p))
    expected={display:DISPLAY,state/'backup-main.txt':BACKUP,svc/'baseline.txt':BASE,svc/'main.lua':LOADER,svc/'_meta.lua':META,state/'manifest.txt':MANIFEST,state/'manifest.sig':SIGNATURE}
    for p,h in expected.items():require(identity(read(p))==h,'identity mismatch: '+p.name)
    require(read(state/'state.txt',512)==STATE,'state not exact stable sequence 13')
    require(read(state/'activated.txt',64)==b'KSD-OTA-ACTIVATED-V1\n','activation mismatch')
    previous=state/'service-before-141.lua'; lock=state/'transition-141.lock'; target=svc/'service.lua'
    for p in [state/'backup-main-alt.txt',state/'transition-141.intent']:
        require(safe_info(p,True) is None,'unexpected existing '+p.name)
    for p in [*expected,state/'state.txt',state/'activated.txt',state/'payload.txt',previous,lock,target,state/'backup-main-alt.txt',state/'transition-141.intent']:
        for suffix in ['.ksd-tmp','.ksd-141-tmp']:
            require(safe_info(p.with_name(p.name+suffix),True) is None,'interrupted write: '+p.name+suffix)
    if safe_info(state/'payload.txt',True):require(identity(read(state/'payload.txt'))==DISPLAY,'unexpected staged payload')
    saved=safe_info(previous,True) is not None
    locked=safe_info(lock,True) is not None
    if saved:require(identity(read(previous))==OLD,'previous service mismatch')
    if locked:require(read(lock,0)==b'','lock not empty')
    service=identity(read(target))
    require(service in (OLD,NEW),'unknown service')
    if service==NEW:require(saved and locked,'replacement lacks backup or lock')
    return {'status':'new_service_present' if service==NEW else 'old_service_present', 'previous_preserved':saved,'lock_present':locked,'sequence':13,'write_authorized':False,'offline_exclusivity_proven':False}

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('koreader',type=Path)
    args=parser.parse_args()
    try:print(json.dumps(audit(args.koreader),indent=2))
    except (ValueError,OSError) as e:parser.exit(1,'BLOCKED: '+str(e)+'\n')

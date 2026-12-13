"""Experimental supervised offline migration; never a Wi-Fi release tool.
CLI intentionally read-only until explicit approval and Windows qualification.
The write routine is exercised only on host scratch fixtures for now.
"""
import argparse
import json
import os
from pathlib import Path
import stat
import plan

# These are the only live files the write routine may change.
REL_SERVICE = Path('plugins/ksd_ota_validacao.koplugin/service.lua')
REL_STATE = Path('settings/ksd-ota-release-v1')
REL_PREVIOUS = REL_STATE/'service-before-141.lua'
REL_LOCK = REL_STATE/'transition-141.lock'
REL_STAGE = REL_SERVICE.with_name('service.lua.ksd-141-tmp')
PROTECTED = [Path('plugins/digitalclock.koplugin/main.lua'),
    REL_SERVICE.parent/'baseline.txt', REL_SERVICE.parent/'main.lua', REL_SERVICE.parent/'_meta.lua',
    *[REL_STATE/n for n in ('state.txt','activated.txt','manifest.txt','manifest.sig','backup-main.txt')]]


def snapshot(root):
    return {str(p): plan.read(root/p) for p in PROTECTED}


def write_new(path, data):
    # O_EXCL: never truncate an existing file. On failure retain evidence.
    with path.open('xb') as f:
        if f.write(data) != len(data):
            raise OSError('short write')
        f.flush()
        os.fsync(f.fileno())
    if plan.read(path) != data:
        raise OSError('write verification failed: '+path.name)


def sync_dir(path):
    # Linux fixture supports directory fsync; Windows requires a qualified
    # implementation and safe-eject. Do not imply power-loss durability.
    fd = os.open(path, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    try: os.fsync(fd)
    finally: os.close(fd)


def migrate_fixture(root, candidate, backup, *, cut=lambda phase: None):
    """Host scratch only. No entry point for an installed Kindle."""
    root, backup = Path(root).absolute(), Path(backup).absolute()
    plan.require(root.parent.name.startswith('ksd-offline-fixture-') and root.name=='koreader' and backup==root.parent/'pc-backup', 'scratch fixture required')
    plan.require(os.name=='posix' and hasattr(os,'O_DIRECTORY'), 'Linux host required')
    plan.require(plan.identity(candidate)==plan.NEW, 'candidate identity mismatch')
    initial=plan.audit(root)
    plan.require(initial['status']=='old_service_present' and not initial['previous_preserved'] and not initial['lock_present'], 'not a fresh migration; review required')
    original=plan.read(root/REL_SERVICE)
    stable=snapshot(root)
    payload=root/REL_STATE/'payload.txt'
    if plan.safe_info(payload,True) is not None:
        stable[str(REL_STATE/'payload.txt')]=plan.read(payload)
    plan.require(plan.identity(original)==plan.OLD, 'original service changed')
    # Complete local backup BEFORE a device-side write. Existing destination
    # is rejected. Manifest/bytes preserved separately; no key is collected.
    backup.mkdir()
    for rel,data in {**stable,str(REL_SERVICE):original}.items():
        dest=backup/rel
        dest.parent.mkdir(parents=True,exist_ok=True)
        write_new(dest,data)
    for d in sorted([p for p in backup.rglob('*') if p.is_dir()],key=lambda p:len(p.parts),reverse=True):sync_dir(d)
    sync_dir(backup);sync_dir(backup.parent)
    for rel,data in {**stable,str(REL_SERVICE):original}.items():
        plan.require(plan.read(backup/rel)==data,'external backup verification failed')
    cut('backup_verified')
    def preserved():
        for rel,data in stable.items():plan.require(plan.read(root/rel)==data,'protected file changed: '+rel)
        if str(REL_STATE/'payload.txt') not in stable:
            plan.require(plan.safe_info(payload,True) is None,'unexpected payload appeared')
    def old_service():
        preserved();plan.require(plan.read(root/REL_SERVICE)==original,'service changed')
    plan.require(plan.audit(root)==initial,'preflight changed')
    old_service()
    write_new(root/REL_PREVIOUS,original);sync_dir(root/REL_STATE)
    cut('previous_verified')
    old_service()
    write_new(root/REL_LOCK,b'');sync_dir(root/REL_STATE)
    cut('lock_verified')
    status=plan.audit(root)
    plan.require(status['status']=='old_service_present' and status['previous_preserved'] and status['lock_present'],'backup/lock invalid')
    old_service()
    write_new(root/REL_STAGE,candidate);sync_dir((root/REL_STAGE).parent)
    cut('stage_verified')
    old_service()
    plan.require(plan.read(root/REL_PREVIOUS)==original and plan.read(root/REL_LOCK,0)==b'' and plan.read(root/REL_STAGE)==candidate,'staged migration changed')
    os.replace(root/REL_STAGE,root/REL_SERVICE)
    cut('replaced')
    sync_dir((root/REL_SERVICE).parent)
    preserved()
    result=plan.audit(root)
    plan.require(result['status']=='new_service_present','replacement not verified')
    plan.require(plan.read(root/REL_SERVICE)==candidate,'new bytes differ')
    cut('complete')
    return result


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('koreader',type=Path)
    a=p.parse_args()
    print(json.dumps(plan.audit(a.koreader),indent=2))
    print('Somente leitura. Nenhuma instalacao autorizada.')

if __name__=='__main__':main()

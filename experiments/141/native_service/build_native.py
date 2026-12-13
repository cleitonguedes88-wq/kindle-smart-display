"""Rebuild unsigned migrated OTA service from previously pinned candidate.
Only host files; never an install or publication tool.
"""
from hashlib import sha256
from pathlib import Path
import argparse

SOURCE = 'a6041927147be7fcb42a002f98e42ea03fa2aa80d1d4098292ed7624e3ffb35b'
LOCK_BLOB = '71ad3d7d333452b0cf189cea910203d988bce3bb'
PUT_BLOB = '64c75440c3b3cfc66594ba5a3742ddbb3af4a9c5'
EXPECTED = '3d68e7ea58e236abf781b439bedc8d72e67fd280a79aa4f98c4244c03a5846c3'

def git_blob(data):
    from hashlib import sha1
    return sha1(b'blob '+str(len(data)).encode()+b'\0'+data).hexdigest()

def transform(raw, lock, put):
    if sha256(raw).hexdigest()!=SOURCE or git_blob(lock)!=LOCK_BLOB or git_blob(put)!=PUT_BLOB:
        raise ValueError('source identity mismatch')
    text=raw.decode('utf-8')
    def replace(old,new):
        nonlocal text
        if text.count(old)!=1: raise ValueError('anchor not unique: '+old[:60])
        text=text.replace(old,new,1)
    anchor='local DataStorage=require("datastorage")\n'
    replace(anchor,anchor+'local NativeLock=(function()\n'+lock.decode()+'end)()\nlocal NativePut=(function()\n'+put.decode()+'end)()\n')
    a=text.index('local function sync()\n'); b=text.index('local function validhash(s)',a)
    text=text[:a]+'''-- All migrated operations share the same persistent lock; no fork under lock.
local ROOT="/mnt/us/koreader"
local activeLock
local function directory(create)
    assert(not create,"Ativacao inicial nao permitida neste servico migrado")
    local settings=DataStorage:getSettingsDir()
    if settings=="./settings" then
        assert(lfs.currentdir()==ROOT,"Diretorio KOReader invalido")
        settings=ROOT.."/settings"
    end
    assert(settings==ROOT.."/settings" and DataStorage:getFullDataDir()==ROOT,"Diretorio settings invalido")
    local d=settings.."/ksd-ota-release-v1"
    for _,p in ipairs({"/mnt","/mnt/us",ROOT,ROOT.."/plugins",TARGET_DIR,ROOT.."/plugins/ksd_ota_validacao.koplugin",settings,d}) do
        assert(mode(p)=="directory","Pasta invalida: "..p)
    end
    return d
end
local function withOperation(fn)
    assert(not activeLock,"Operacao OTA aninhada")
    local lock=NativeLock.new(directory().."/transition-141.lock",lfs)
    return lock.withLock(function()
        activeLock=lock
        local ok,r=pcall(fn)
        activeLock=nil
        if not ok then error(r,0) end
        return r
    end)
end
local function put(p,s)
    assert(activeLock and activeLock.held(),"Gravacao sem bloqueio")
    local a,_,errno=lfs.symlinkattributes(p..".ksd-tmp")
    assert(not a and errno==2,"Temporario legado presente ou indeterminado; bloqueado")
    return NativePut.put(p,s,lfs,activeLock.held)
end
''' + text[b:]
    a=text.index('local function activate()\n');b=text.index('local function parseManifest(',a)
    text=text[:a]+'''local function activate()
    error("Servico migrado: ativacao inicial bloqueada; preserve o estado OTA existente",0)
end
'''+text[b:]
    replace('            local ok,e=pcall(fn)\n','            local ok,e=pcall(withOperation,fn)\n')
    replace('    local ok,t=pcall(function()\n','    local ok,t=pcall(withOperation,function()\n')
    replace('    local valid,e=pcall(function()ready(directory())end)\n','    local valid,e=pcall(withOperation,function()ready(directory())end)\n')
    replace('        local pass,report=pcall(prepare)\n','        local pass,report=pcall(withOperation,prepare)\n')
    replace('    confirm(t,"Ativar OTA apenas na base V1.1? Nao redefine estado existente.","Ativar",activate,"OTA ativado. Reinicie o KOReader.")\n','    reset(t,"confirm"); info("Servico migrado: ativacao inicial bloqueada. Estado OTA preservado.")\n')
    replace('KSD-OTA-141-SESSION-V1','KSD-OTA-141-NATIVE-V1')
    return text.encode('utf-8')

def build(source,lock,put,out):
    data=transform(source.read_bytes(),lock.read_bytes(),put.read_bytes())
    if sha256(data).hexdigest()!=EXPECTED: raise ValueError('candidate identity mismatch')
    with out.open('xb') as f: f.write(data)
    return EXPECTED

if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    for name in ('source','lock','put','output'):p.add_argument(name,type=Path)
    a=p.parse_args();print(build(a.source,a.lock,a.put,a.output))

"""Exact signed recovery patch and migration; no access to device files."""
from pathlib import Path
import hashlib
import re
import shutil
import subprocess
import tempfile

src=(Path(__file__).resolve().parents[1]/"ksd-main.lua").read_text()
version=tuple(map(int,re.search(r"V(\d+\.\d+\.\d+)",src.splitlines()[0]).group(1).split(".")))
base=re.search(r'local revised=\[=====\[(.*?)\]=====\]',src,re.S).group(1)
def sha(s): return hashlib.sha256(s.encode()).hexdigest()
assert sha(base)=="0bec63805274706d28cc0d6132287afdb7a7eaf9f6ac70b5a5e8d1d107998b64"
def apply(old,pairs):
    for before,after in pairs:
        assert old.count(before)==1
        old=old.replace(before,after,1)
    return old
pairs=re.findall(r'replaceOnce\(\[=======\[(.*?)\]=======\],\[=======\[(.*?)\]=======\]\)',src,re.S)
if version < (1,10,21):
    assert version==(1,10,20) and not pairs and 'local stage2c=action' not in src
    print("OK: signed pre-recovery bootstrap remains unchanged")
    raise SystemExit(0)
prior=apply(base,re.findall(r'replaceOnce\(\[======\[(.*?)\]======\],\[======\[(.*?)\]======\]\)',src,re.S))
assert sha(prior)=="682506e7119620c3022bbfbb4d0ac1473623a34520b1749a61ad0dfda2fc1664"
assert len(pairs)==3
new=apply(prior,pairs)
assert sha(new) in src and sha(new)!=sha(prior)
assert len(src.encode())<=1048576 and len(new.encode())<=131072
assert 'ksd_revision="KSD-OTA-S2A-V1",ksd_transition_revision="KSD-OTA-S2B-V1",ksd_recovery_revision="KSD-OTA-S2C-V1"' in new
# No changes to signature policy, transaction operations, anti-replay,
# exact-base routing, worker, or earlier native filesystem write authority.
for start,end in [('local NativeLock=','local function unhex('),
                  ('local pub=','local Service='),
                  ('local ReleaseQuery=','local Seamless=')]:
    assert prior[prior.index(start):prior.index(end)]==new[new.index(start):new.index(end)]
for name in ("seamlessCommitted","ready","recover","install","selectReleaseMetadata"):
    pat=rf'^local function {name}\([^\n]*\)\n.*?^end$'
    assert re.search(pat,prior,re.S|re.M).group()==re.search(pat,new,re.S|re.M).group(),name
assert 'current.ksd_recovery_revision=="KSD-OTA-S2C-V1" then check()' in src

branch=src[src.index('            elseif action=="ota2" then'):src.index('            elseif action=="ssh" then\n                assert(key')]
branch=branch.replace('            elseif action=="ota2" then','local function migrate()',1)+'\nend\n'
hashes=re.findall(r'\["([^"]+\.lua)"\]="([a-f0-9]{64})"',branch)
assert len(hashes)==11
hashmap='{'+','.join('["'+n+'"]="'+h+'"' for n,h in hashes)+'}'
setup=r'''
local root="/mnt/us/koreader";local state=root.."/settings/ksd-ota-release-v1"
local folder=root.."/plugins/ksd_ota_validacao.koplugin";local path=folder.."/service.lua"
local a,b,c="BASEHASH","PRIORHASH","NEWHASH"
local expected=HASHMAP
local stage2b,stage2c=true,true
local files,info,marker,launcher,writes,failAt
local Screen={getSize=function()return {w=1024,h=758}end}
local Device={screen_saver_mode=false};local UIManager={restartKOReader=function()end}
local lfs={symlinkattributes=function(p)
 if p=="/tmp/ksd-seamless-production-v1" and marker then return "directory" end
 if p==root.."/ota/koreader.updated.tar" and launcher then return "file" end
 return nil,nil,2
end}
local lock={held=function()return true end}
local function safeDir(p)assert(p==folder or p==root.."/ota")end
local function readFile(p,n,opt)local v=files[p];assert(v or opt);return v end
local function hash(s)
 if s==BASE then return a elseif s==PRIOR then return b elseif s==NEW then return c
 elseif s=="unknown" then return string.rep("9",64) end
 return assert(expected[s],"unrecognized bytes")
end
local NativePut={put=function(p,s,l,h,q)
 writes=writes+1;assert(h() and q==true)
 if failAt==writes then error("write fault") end
 files[p]=s
end}
local function reset()
 files={};for name in pairs(expected)do files[folder.."/"..name]=name end
 files[path]=PRIOR;info={highest=54,pending="-",service=b}
 marker=false;launcher=false;writes=0;failAt=nil
end
'''.replace("BASEHASH",sha(base)).replace("PRIORHASH",sha(prior)).replace("NEWHASH",sha(new)).replace("HASHMAP",hashmap)
migration='local BASE=[=========['+base+']=========]\nlocal PRIOR=[=========['+prior+']=========]\nlocal NEW=[=========['+new+']=========]\n'+setup+branch+r'''
local backup=state.."/service-before-stage2c-"..b..".lua"
reset();assert(migrate()=="KSD_OTA2_RESTART" and files[backup]==PRIOR and files[path]==NEW and writes==2)
info.service=c;assert(migrate()=="KSD_OTA2_RESTART" and writes==2)
for _,kind in ipairs({"sequence","pending","marker","launcher","unknown","wrongbase","badinfo","badbackup","unknownModule","failure1","failure2"})do
 reset()
 if kind=="sequence" then info.highest=53
 elseif kind=="pending" then info.pending=c
 elseif kind=="marker" then marker=true
 elseif kind=="launcher" then launcher=true
 elseif kind=="unknown" then files[path]="unknown"
 elseif kind=="wrongbase" then files[path]=BASE;info.service=a
 elseif kind=="badinfo" then info.service=a
 elseif kind=="badbackup" then files[backup]="unknown"
 elseif kind=="unknownModule" then files[folder.."/worker.lua"]="unknown"
 elseif kind=="failure1" then failAt=1
 elseif kind=="failure2" then failAt=2 end
 assert(not pcall(migrate),kind);assert(files[path]~=NEW,kind)
 if kind=="failure2" then
  assert(files[backup]==PRIOR);failAt=nil
  assert(migrate()=="KSD_OTA2_RESTART" and files[path]==NEW)
 elseif kind~="failure1" then assert(writes==0,kind) end
end
print("OK: exact stage2C migration, known predecessor only, idempotence, module/marker/sequence/pending gates, backup and retry")
'''
# Run the actual binding that revalidates the signed installation under lock
# immediately before any marker change, not a reimplementation of it.
start=new.index("            finishMarker=function(r,fn)")
end=new.index("            phase=function(v)",start)
wrapper=r'''
local available,held,committed,mutations=true,false,true,0
local activeLock={held=function()return held end}
local function withOperation(fn)
 assert(available and not held);held=true
 local ok,res=pcall(fn);held=false
 if not ok then error(res) end
 return res
end
local function seamlessCommitted(r)assert(held and r=="record");return committed end
local native={
'''+new[start:end]+r'''
}
local function mutate(guard)assert(held and guard());mutations=mutations+1;return true end
assert(native.finishMarker("record",mutate) and mutations==1 and not held)
committed=false;assert(not pcall(native.finishMarker,"record",mutate) and mutations==1 and not held)
committed=true;available=false;assert(not pcall(native.finishMarker,"record",mutate) and mutations==1 and not held)
available=true;assert(not pcall(native.finishMarker,"bad",mutate) and mutations==1 and not held)
print("OK: marker mutation binds the exact signed commit and the cooperative lock")
'''
# The real adapter must recheck the live marker under the same lock as
# prepare/install, including the race between UI inspection and worker start.
adapter=new[new.index("local function requireClearReturn()"):new.index("local function checkSource(useLocal)")]
adapter_checks=r'''
local held,available=false,true
local kind="absent";local queried,installed=0,0
local activeLock={held=function()return held end}
local lfs={symlinkattributes=function()
 assert(held)
 if kind=="absent" then return nil,nil,2 end
 if kind=="denied" then return nil,nil,13 end
 return "directory"
end}
local function withOperation(fn)
 assert(available and not held);held=true
 local ok,res=pcall(fn);held=false
 if not ok then error(res) end
 return res
end
local localQuery=false
local function seamlessPrepare(v)assert(held and v==false);queried=queried+1;return "READY" end
local function install(m)assert(held and m=="digest");installed=installed+1 end
local Seamless={new=function(a)return a end}
local seamless
'''+adapter+r'''
local a=seamlessAdapter()
for _,k in ipairs({"marker","denied"})do
 kind=k;assert(not pcall(a.prepare) and not pcall(a.install,{manifest="digest"}))
 assert(queried==0 and installed==0 and not held)
end
kind="absent";available=false;assert(not pcall(a.prepare) and not pcall(a.install,{manifest="digest"}))
available=true;assert(a.prepare()=="READY" and queried==1)
-- Marker arrives after query but before the install worker obtains the lock.
kind="marker";assert(not pcall(a.install,{manifest="digest"}) and installed==0)
kind="absent";assert(a.install({manifest="digest"}) and installed==1)
print("OK: prepare/install recheck return marker inside native lock; new live marker blocks worker")
'''
runner=next(shutil.which(x) for x in ("luajit","texlua","lua") if shutil.which(x))
with tempfile.TemporaryDirectory() as tmp:
    for name,code in (("migration",migration),("lock",wrapper),("adapter",adapter_checks)):
        p=Path(tmp)/(name+".lua");p.write_text(code)
        subprocess.run([runner,str(p)],check=True,timeout=30)
    p=Path(tmp)/"service.lua";p.write_text(new)
    syntax=Path(tmp)/"syntax.lua";syntax.write_text("assert(loadfile("+repr(str(p))+"))\n")
    subprocess.run([runner,str(syntax)],check=True,timeout=20)

"""Active signed-transition service/migration checks with synthetic I/O.

The V1.10.19 bootstrap has no transition patch; later versions must have it.
The existing stage2A and transaction tests remain mandatory.
"""
from pathlib import Path
import hashlib
import re
import shutil
import subprocess
import tempfile

src=(Path(__file__).resolve().parents[1]/"ksd-main.lua").read_text()
version=tuple(map(int,re.search(r"V(\d+\.\d+\.\d+)",src.splitlines()[0]).group(1).split(".")))
old=re.search(r'local revised=\[=====\[(.*?)\]=====\]',src,re.S).group(1)
oldhash=hashlib.sha256(old.encode()).hexdigest()
assert oldhash=="0bec63805274706d28cc0d6132287afdb7a7eaf9f6ac70b5a5e8d1d107998b64"
if version < (1,10,20):
    assert version==(1,10,19) and "local stage2b=action" not in src
    print("OK: pre-transition bootstrap remains exact signed stage2A")
    raise SystemExit(0)
pairs=re.findall(r'replaceOnce\(\[======\[(.*?)\]======\],\[======\[(.*?)\]======\]\)',src,re.S)
assert len(pairs)==4
new=old
for before,after in pairs:
    assert new.count(before)==1
    new=new.replace(before,after,1)
newhash=hashlib.sha256(new.encode()).hexdigest()
assert newhash in src and newhash!=oldhash
assert len(src.encode())<=1048576 and len(new.encode())<=131072
assert 'ksd_revision="KSD-OTA-S2A-V1",ksd_transition_revision="KSD-OTA-S2B-V1"' in new
assert 'current.ksd_transition_revision=="KSD-OTA-S2B-V1"' in src
# The only changes to the service are the four deterministic replacements.
for name in ['cryptoTest','parseManifest','authenticate','verifyPayload','install','recover','ready','saveState','stageBackup','seamlessCommitted']:
    pat=rf'^local function {name}\([^\n]*\)\n.*?^end$'
    assert re.search(pat,old,re.S|re.M).group()==re.search(pat,new,re.S|re.M).group(),name
for start,end in [('local NativeLock=','local function unhex('),('local pub=','local base=')]:
    assert old[old.index(start):old.index(end)]==new[new.index(start):new.index(end)]
assert 'local msg,sig=selectReleaseMetadata(st,fetch,localSource' in new
query=new[new.index('local ReleaseQuery='):new.index('local function seamlessPrepare(')]
def extract(name):
    return re.search(rf'^local function {name}\([^\n]*\).*?^end$',new,re.S|re.M).group()
# validhash is one-line, so use exact line.
helpers=new[new.index('local function validhash('):new.index('local function decodeState(')]+extract("parseManifest")+'\n'
checks=r'''
local A,B,C,D=string.rep("a",64),string.rep("b",64),string.rep("c",64),string.rep("d",64)
local now=1800000000
local function manifest(seq,sha,base,expiry)
 return "KSD-OTA-RELEASE-V1\nproject=kindle-smart-display\nchannel=stable\nsequence="..seq.."\nversion=1.10.20\nexpires="..expiry.."\nsize=999\nsha256="..sha.."\nbase_sha256="..base.."\npayload=ksd-main.lua\n"
end
local st={active=A,highest=52,backup=D,pending="-",size=999}
local canonical,alternate,cSig,aSig,fetches
local function reset()
 canonical=manifest(54,C,B,now+60)
 alternate=manifest(54,C,A,now+60)
 cSig=string.rep("c",384);aSig=string.rep("a",384);fetches=0
 st.active=A;st.highest=52
end
local function fetch(n,limit)
 fetches=fetches+1
 if n=="ksd-manifest.txt" then assert(limit==2048);return canonical
 elseif n=="ksd-manifest.sig" then assert(limit==384);return cSig
 elseif n=="ksd-transitions/"..st.active..".txt" then assert(limit==2048);return alternate
 elseif n=="ksd-transitions/"..st.active..".sig" then assert(limit==384);return aSig end
 error("unexpected endpoint")
end
-- Test double treats even deliberately mismatched metadata as signed; equality must still reject it.
local function verify(m,s) return (m==canonical and s==string.rep("c",384)) or (m==alternate and s==string.rep("a",384)) end
local function run(localSource) return pcall(selectReleaseMetadata,st,fetch,localSource,verify,now) end
reset();local ok,m,s=run(false);assert(ok and m==alternate and s==aSig and fetches==4)
assert(parseManifest(m,now,st).base==A)
local result=ReleaseQuery.inspect{held=function()return true end,snapshot=function()return st end,download=function(n)return n=="ksd-manifest.txt" and m or s end,verify=verify,now=function()return now end,authenticate=function(raw,signature,base)return parseManifest(raw,now,base)end}
assert(result.status=="available" and result.sequence==54)
reset();st.active=B;ok,m,s=run(false);assert(ok and m==canonical and fetches==2)
reset();ok,m,s=run(true);assert(ok and m==canonical and fetches==2 and not pcall(parseManifest,m,now,st))
reset();st.highest=54;st.active=C;canonical=manifest(54,C,B,now-1);ok,m,s=run(false);assert(ok and m==canonical and fetches==2)
result=ReleaseQuery.inspect{held=function()return true end,snapshot=function()return st end,download=function(n)return n=="ksd-manifest.txt" and m or s end,verify=verify,now=function()return now end,authenticate=function()error("already installed")end}
assert(result.status=="current")
for _,kind in ipairs({"expired","stale","badCanonicalSig","wrongPayload","wrongBase","wrongSequence","wrongExpiry","wrongSig","missing","alreadyActive"}) do
 reset()
 if kind=="expired" then canonical=manifest(54,C,B,now-1)
 elseif kind=="stale" then st.highest=54
 elseif kind=="badCanonicalSig" then cSig=string.rep("x",384)
 elseif kind=="wrongPayload" then alternate=manifest(54,D,A,now+60)
 elseif kind=="wrongBase" then alternate=manifest(54,C,D,now+60)
 elseif kind=="wrongSequence" then alternate=manifest(55,C,A,now+60)
 elseif kind=="wrongExpiry" then alternate=manifest(54,C,A,now+61)
 elseif kind=="wrongSig" then aSig=string.rep("x",384)
 elseif kind=="missing" then alternate=nil
 elseif kind=="alreadyActive" then st.active=C end
 assert(not run(false),kind)
 if kind=="expired" or kind=="stale" or kind=="badCanonicalSig" or kind=="alreadyActive" then assert(fetches==2,kind) end
end
print("OK: canonical and exact transition selection, current expiry behavior, restored base, old sequence and all metadata/signature mismatches")
'''
query="local MAX,MIN_TIME=1048576,1797033600\n"+helpers+query+checks
# Verify actual migration code with the real old/new bytes, rejecting any unexpected construction.
branch=src[src.index('            elseif action=="ota2" then'):src.index('            elseif action=="ssh" then\n                assert(key')]
branch=branch.replace('            elseif action=="ota2" then','local function migrate()',1)+'\nend\n'
hashes=re.findall(r'\["([^"]+\.lua)"\]="([a-f0-9]{64})"',branch)
assert len(hashes)==11
hashmap='{'+','.join('["'+n+'"]="'+h+'"' for n,h in hashes)+'}'
preamble=r'''
local root="/mnt/us/koreader";local state=root.."/settings/ksd-ota-release-v1"
local folder=root.."/plugins/ksd_ota_validacao.koplugin";local path=folder.."/service.lua"
local oldHash="OLDHASH";local newDigest="NEWHASH";local expected=HASHMAP
local stage2b=true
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
 if s==OLD then return oldHash elseif s==NEW then return newDigest elseif s=="unknown" then return string.rep("9",64) end
 return assert(expected[s],"unrecognized bytes")
end
local NativePut={put=function(p,s,l,h,q)
 writes=writes+1;assert(h() and q==true)
 if failAt==writes then error("write fault") end
 files[p]=s
end}
local function reset()
 files={};for name in pairs(expected)do files[folder.."/"..name]=name end
 files[path]=OLD;info={highest=53,pending="-",service=oldHash}
 marker=false;launcher=false;writes=0;failAt=nil
end
'''.replace("OLDHASH",oldhash).replace("NEWHASH",newhash).replace("HASHMAP",hashmap)
migration='local OLD=[=========['+old+']=========]\nlocal NEW=[=========['+new+']=========]\n'+preamble+branch+r'''
local backup=state.."/service-before-stage2b-"..oldHash..".lua"
reset();assert(migrate()=="KSD_OTA2_RESTART" and files[backup]==OLD and files[path]==NEW and writes==2)
info.service=newDigest;assert(migrate()=="KSD_OTA2_RESTART" and writes==2)
for _,kind in ipairs({"sequence","marker","launcher","unknown","badbackup","unknownModule","failure1","failure2"})do
 reset()
 if kind=="sequence" then info.highest=52
 elseif kind=="marker" then marker=true
 elseif kind=="launcher" then launcher=true
 elseif kind=="unknown" then files[path]="unknown"
 elseif kind=="badbackup" then files[backup]="unknown"
 elseif kind=="unknownModule" then files[folder.."/worker.lua"]="unknown"
 elseif kind=="failure1" then failAt=1
 elseif kind=="failure2" then failAt=2 end
 assert(not pcall(migrate),kind)
 assert(files[path]~=NEW,kind)
 if kind=="failure2" then
  assert(files[backup]==OLD);failAt=nil
  assert(migrate()=="KSD_OTA2_RESTART" and files[path]==NEW)
 elseif kind~="failure1" then assert(writes==0,kind) end
end
print("OK: exact Lua patch output, migration backup, idempotence, unknown bytes and failure/retry")
'''
runner=next(shutil.which(x) for x in ("luajit","texlua","lua") if shutil.which(x))
with tempfile.TemporaryDirectory() as tmp:
    for name,code in (("query",query),("migration",migration)):
        p=Path(tmp)/(name+".lua");p.write_text(code)
        subprocess.run([runner,str(p)],check=True,timeout=30)
    p=Path(tmp)/"service.lua";p.write_text(new)
    loader=Path(tmp)/"syntax.lua";loader.write_text("assert(loadfile("+repr(str(p))+"))\n")
    subprocess.run([runner,str(loader)],check=True,timeout=20)

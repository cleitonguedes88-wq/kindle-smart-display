"""Run exact embedded OTA 2A routines under deterministic Lua doubles.
No real user files, workers, credentials, process termination or network calls.
"""
from pathlib import Path
import hashlib,re,shutil,subprocess,tempfile
root=Path(__file__).resolve().parents[1]
src=(root/'ksd-main.lua').read_text()
legacy=re.search(r'local bytes=\[====\[(.*?)\]====\]',src,re.S).group(1)
revised=re.search(r'local revised=\[=====\[(.*?)\]=====\]',src,re.S).group(1)
digest=hashlib.sha256(revised.encode()).hexdigest()
assert digest in src and len(src.encode())<=1048576
assert hashlib.sha256(legacy.encode()).hexdigest()=="deb1f116f5278ac7c47becb9d7a7e5ec81c6f86c9c7f312a32d0a0edd10d8327"
# Critical write authority still uses exact same audited functions and key.
for name in ['download','cryptoTest','parseManifest','authenticate','verifyPayload','install','recover','ready','saveState','stageBackup','seamlessCommitted']:
    pattern=rf'^local function {name}\([^\n]*\)\n.*?^end$'
    assert re.search(pattern,legacy,re.S|re.M).group()==re.search(pattern,revised,re.S|re.M).group(),name
for start,end in [('local NativeLock=','local function unhex('),('local pub=','local base=')]:
    assert legacy[legacy.index(start):legacy.index(end)]==revised[revised.index(start):revised.index(end)]
assert "KSD-OTA-S2A-V1" in revised
assert 'dofile(ROOT.."/plugins/ksd_ota_validacao.koplugin/release_query.lua")' not in revised
query=revised[revised.index('local ReleaseQuery='):revised.index('local function seamlessPrepare(')]
worker=revised[revised.index('local Worker='):revised.index('local Seamless=')]
seamless=revised[revised.index('local Seamless='):revised.index('local seamless\nlocal localQuery')]
check_query=r'''
local now=1800000000
local A,B,C=string.rep("a",64),string.rep("b",64),string.rep("c",64)
local st={highest=50,active=B,backup=A,pending="-",size=999}
local signed,locked=true,true
local authcalls=0
local function request(seq,digest,base,expiry,size)
 local raw="KSD-OTA-RELEASE-V1\nproject=kindle-smart-display\nchannel=stable\nsequence="..seq.."\nversion=1.10.19\nexpires="..expiry.."\nsize="..(size or 999).."\nsha256="..digest.."\nbase_sha256="..base.."\npayload=ksd-main.lua\n"
 return pcall(ReleaseQuery.inspect,{
 held=function()return locked end,snapshot=function()return st end,
 download=function(n)return n=="ksd-manifest.txt" and raw or string.rep("s",384) end,
 verify=function()return signed end,now=function()return now end,
 authenticate=function()authcalls=authcalls+1;return {seq=seq,sha=digest,base=base,version="1.10.19",size=size or 999}end})
end
local ok,r=request(50,B,A,now-1);assert(ok and r.status=="current" and authcalls==0)
ok,r=request(51,C,B,now+1);assert(ok and r.status=="available" and authcalls==1)
assert(not request(51,C,B,now-1) and authcalls==1)
assert(not request(51,C,A,now+1) and authcalls==1)
assert(not request(49,A,B,now+1) and authcalls==1)
assert(not request(50,C,B,now+1))
assert(not request(50,B,A,now-1,998))
signed=false;assert(not request(50,B,A,now-1));signed=true
locked=false;assert(not request(50,B,A,now-1));locked=true
st.pending=C;assert(not request(50,B,A,now-1));st.pending="-"
st.active=A;assert(not request(50,B,A,now-1));assert(not request(51,C,B,now+1))
print("OK: expired current signed release; expiry and exact base still enforced on installations; anti-downgrade, incorrect signature/size, pending state and lock")
'''
check_worker=r'''
local now,child,group,closed,reads=0,0,0,0,0
local exitcode=0
local p={now=function()return now end,waitpid=function()return child,exitcode,0 end,
 probeGroup=function()return group,group==-1 and 3 or 0 end,
 nonblocking=function()return true end,read=function()reads=reads+1;return reads==1 and "OK" or "" end,
 close=function()closed=closed+1;return true end}
local m=Worker.new(p,101,8,120)
assert(m.poll()=="waiting");now=120;assert(m.poll()=="overdue")
assert(m.poll()=="waiting" and closed==0)
child=101;assert(m.poll()=="waiting" and closed==0)
group=-1;local s,r=m.poll();assert(s=="late" and r=="OK" and closed==1)
assert(m.poll()=="uncertain" and closed==1)
now=0;closed=0;reads=0;local normal=Worker.new(p,101,8,120);s,r=normal.poll();assert(s=="ok" and r=="OK" and closed==1)
now=120;closed=0;reads=0;exitcode=1;local failed=Worker.new(p,101,8,120)
assert(failed.poll()=="overdue");assert(failed.poll()=="failed" and closed==1)
child=-1;exitcode=0;closed=0;local unknown=Worker.new(p,101,8,999)
assert(unknown.poll()=="uncertain" and closed==0)
print("OK: deadline reported once; never closes live worker or pretends it exited; late completion verified by caller")
'''
check_seamless=r'''
local function scenario(kind)
 local phase,held,shown,closed,started,consumed,notices,verified,restarted="idle",false,nil,0,0,0,0,0,0
 local marker=kind=="marker" and "record" or nil
 local actions,done,overdue,queue=nil,nil,nil,{}
 local record={version="1.10.19",manifest="M"}
 local function deferred(_,fn)queue[#queue+1]=fn end
 local function tick()local fn=table.remove(queue,1);assert(fn);fn()end
 local native={prepare=function()end,install=function()end,
 verify=function()verified=verified+1;return kind~="badmarker" and kind~="badverify"end,
 ready=function()return kind~="badready"end,phase=function(v)phase=v end,idle=function()return phase=="idle"end}
 local E={
 safe=function()return true end,acquire=function()assert(not held);held=true;return true end,
 release=function()held=false;closed=closed+1;return true end,intact=function()return held end,
 start=function(fn,cb,warning)started=started+1;done=cb;overdue=warning;return true end,
 renderer=function(a)actions=a;return {render=function(f)shown=f.phase;return true end}end,
 defer=deferred,notice=function()notices=notices+1 end,restart=function()restarted=restarted+1;return true end,
 readMarker=function()return marker,marker and "present" or "absent"end,
 consume=function(raw)assert(raw==marker);marker=nil;consumed=consumed+1;return true end,
 record={decodeReport=function(v)return v=="READY" and record or nil end,unpack=function()return record,{} end},
 identity={transition=function()return kind~="badmarker"end},
 measure=function()return {}end,originGone=function()return true end,
 writeMarker=function()marker="record";return true end}
 if kind=="badmarker" then marker="record" end
 local s=Seamless.new(native,E)
 s.check()
 if kind=="badmarker" then assert(notices==1 and consumed==0 and started==0 and phase=="idle");return end
 if kind=="marker" then assert(consumed==1 and verified==1)end
 tick();assert(started==1 and phase=="query" and shown=="checking")
 overdue();assert(shown=="query_blocked" and held and phase=="query")
 if kind=="latequery" or kind=="badready" then
  done("late","READY");assert(shown=="query_failed" and not held)
  assert(phase==(kind=="badready" and "restart" or "idle"))
  return
 end
 done("ok","READY");assert(shown=="confirm" and phase=="confirm" and held)
 actions.authorize();tick();assert(started==2 and phase=="restart" and shown=="installing")
 overdue();assert(shown=="blocked" and phase=="restart" and held and restarted==0)
 done("late","INSTALLED|M")
 if kind=="badverify" then assert(shown=="failed" and not held and restarted==0);return end
 assert(shown=="restart_requested" and marker=="record" and held)
 tick();assert(restarted==1 and not held and verified>=2)
end
for _,s in ipairs({"latequery","badready","lateinstall","badverify","marker","badmarker"})do scenario(s)end
print("OK: overdue UI transitions, no premature unlock, late query discarded, late install verified, valid delayed handoff only")
'''
# Execute the actual migration branch with fake immutable file identities and
# fault-injected writes, not a second implementation of migration policy.
branch=src[src.index('            elseif action=="ota2" then'):src.index('            elseif action=="ssh" then\n                assert(key')]
branch=branch.replace('            elseif action=="ota2" then','local function migrate()',1)+'\nend'
hashes=re.findall(r'\["([^"]+\.lua)"\]="([a-f0-9]{64})"',branch)
assert len(hashes)==11
hashMap='{' + ','.join('["'+n+'"]="'+h+'"' for n,h in hashes)+'}'
check_migrate=r'''
local root="/mnt/us/koreader";local state=root.."/settings/ksd-ota-release-v1"
local folder=root.."/plugins/ksd_ota_validacao.koplugin"
local path=folder.."/service.lua"
local oldHash="deb1f116f5278ac7c47becb9d7a7e5ec81c6f86c9c7f312a32d0a0edd10d8327"
local newHash="DIGEST"
local expected=HASHMAP
local files,info,marker,launcher,writes,failAt={},nil,false,false,0,nil
local Screen={getSize=function()return {w=1024,h=758}end}
local Device={screen_saver_mode=false}
local UIManager={restartKOReader=function()end}
local lfs={symlinkattributes=function(p)
 if p=="/tmp/ksd-seamless-production-v1" and marker then return "directory" end
 if p==root.."/ota/koreader.updated.tar" and launcher then return "file" end
 return nil,nil,2
end}
local lock={held=function()return true end}
local function safeDir(p)assert(p==folder or p==root.."/ota")end
local function readFile(p,n,optional)
 local v=files[p];assert(v or optional,"required file")
 return v
end
local function hash(s)
 if s=="old" then return oldHash elseif s=="unknown" then return string.rep("9",64) elseif s=="new" or s:find("local Service={ksd_revision",1,true) then return newHash end
 return assert(expected[s])
end
local NativePut={put=function(p,s,lfs,held,q)
 writes=writes+1;assert(held() and q==true)
 if failAt==writes then error("injected failure") end
 files[p]=s
end}
local function reset()
 files={};for name in pairs(expected)do files[folder.."/"..name]=name end
 files[path]="old";info={highest=52,pending="-",service=oldHash}
 marker=false;launcher=false;writes=0;failAt=nil
end
'''.replace('DIGEST',digest).replace('HASHMAP',hashMap)+branch+r'''
reset();assert(migrate()=="KSD_OTA2_RESTART" and writes==2 and hash(files[path])==newHash)
local backup=state.."/service-before-stage2a-"..oldHash..".lua"
assert(files[backup]=="old")
info.service=newHash;assert(migrate()=="KSD_OTA2_RESTART" and writes==2)
reset();info.highest=51;assert(not pcall(migrate) and writes==0)
reset();marker=true;assert(not pcall(migrate) and writes==0)
reset();launcher=true;assert(not pcall(migrate) and writes==0)
reset();info.pending=oldHash;assert(not pcall(migrate) and writes==0)
reset();files[path]="unknown";assert(not pcall(migrate) and writes==0)
reset();files[folder.."/worker.lua"]="unknown";assert(not pcall(migrate) and writes==0)
reset();files[backup]="unknown";assert(not pcall(migrate) and writes==0)
reset();failAt=1;assert(not pcall(migrate) and files[path]=="old")
reset();failAt=2;assert(not pcall(migrate) and files[path]=="old" and files[backup]=="old")
failAt=nil;assert(migrate()=="KSD_OTA2_RESTART" and hash(files[path])==newHash)
print("OK: exact known base, backup preservation, unknown file and marker refused, failed writes and retry, idempotent")
'''
runner=next(shutil.which(x) for x in ('luajit','texlua','lua') if shutil.which(x))
with tempfile.TemporaryDirectory() as tmp:
    for name,code in [('query',query+check_query),('worker',worker+check_worker),('seamless',worker+seamless+check_seamless),('migrate',check_migrate)]:
        p=Path(tmp)/(name+'.lua');p.write_text(code)
        subprocess.run([runner,str(p)],check=True,timeout=20)
    p=Path(tmp)/'syntax.lua';p.write_text(revised)
    loader=Path(tmp)/'check.lua';loader.write_text('assert(loadfile('+repr(str(p))+'))\n')
    subprocess.run([runner,str(loader)],check=True,timeout=20)
print("OK: signed embedded updater syntax and critical security functions unchanged")

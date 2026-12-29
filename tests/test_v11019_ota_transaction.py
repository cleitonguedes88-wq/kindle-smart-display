"""Exercise the embedded OTA transaction with synthetic files and write faults.

This runs the actual Lua transaction/state/manifest logic, not NativePut,
cryptography, Linux permissions, FAT, or physical power-loss behavior.
"""
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
source = (root / "ksd-main.lua").read_text()
embedded = re.search(r"local revised=\[=====\[(.*?)\]=====\]", source, re.S).group(1)
transaction = embedded[embedded.index("local function validhash("):embedded.index("local function info(t)")]
setup = r'''
local D,TARGET,BASELINE="/synthetic/state","/synthetic/current","/synthetic/baseline"
local MAX,MIN_TIME=1048576,1797033600
local A,B,C,F=string.rep("a",64),string.rep("b",64),string.rep("c",64),string.rep("f",64)
local original,previous,candidate,baseline="return 10\n","return 9\n","return 11\n","return 1\n"
local BASE_HASH=F
local now=1800000000
local os={time=function()return now end}
local files,failAt,failWhen,calls,sigOK,log
local function directory() return D end
local function mode(path) return files[path] and "file" or nil end
local function read(path,limit)
 local s=assert(files[path],"absent synthetic file")
 assert(#s>0 and #s<=limit,"invalid read size")
 return s
end
local function put(path,s)
 calls=calls+1
 log[#log+1]=path
 if calls==failAt and failWhen=="before" then error("injected write refusal") end
 files[path]=s
 if calls==failAt and failWhen=="after" then error("injected uncertain completion") end
end
local function hash(s)
 if s==original then return A elseif s==previous then return B
 elseif s==candidate then return C elseif s==baseline then return F
 elseif s==files[D.."/manifest.txt"] then return "manifest digest" end
 return string.rep("0",64)
end
local function cryptoTest(msg,sig,payload)
 return sigOK and 1 or 0,hash(payload)
end
local function encode(highest,active,backup,pending)
 return "KSD-STATE-V1\nhighest="..highest.."\nactive="..active.."\nbackup="..backup.."\npending="..pending.."\n"
end
local function manifest(seq,base,expiry)
 return "KSD-OTA-RELEASE-V1\nproject=kindle-smart-display\nchannel=stable\nsequence="..seq.."\nversion=1.10.20\nexpires="..expiry.."\nsize="..#candidate.."\nsha256="..C.."\nbase_sha256="..base.."\npayload=ksd-main.lua\n"
end
local function reset(seq,base,expiry)
 files={
  [TARGET]=original,[BASELINE]=baseline,
  [D.."/activated.txt"]="KSD-OTA-ACTIVATED-V1\n",
  [D.."/state.txt"]=encode(52,A,B,"-"),
  [D.."/backup-main.txt"]=previous,
  [D.."/manifest.txt"]=manifest(seq or 53,base or A,expiry or now+300),
  [D.."/manifest.sig"]=string.rep("s",384),
  [D.."/payload.txt"]=candidate,
 }
 failAt=nil;failWhen=nil;calls=0;sigOK=true;log={}
end
'''
checks = r'''
local function attempt() return pcall(install,"manifest digest") end
local function state() return loadState(D) end
reset();assert(attempt() and calls==4)
assert(state().highest==53 and state().active==C and state().backup==A and state().pending=="-")
assert(ready(D).active==C and files[TARGET]==candidate)
assert(files[D.."/backup-main.txt"]==previous and files[D.."/backup-main-alt.txt"]==original)
assert(log[1]==D.."/backup-main-alt.txt" and log[2]==D.."/state.txt" and log[3]==TARGET and log[4]==D.."/state.txt")
-- Refuse stale or mismatched releases, expiry, bad signature, altered payload and missing baseline before writing.
for _,kind in ipairs({"stale","base","expiry","signature","payload","baseline","backup","state","activation"}) do
 reset()
 if kind=="stale" then files[D.."/manifest.txt"]=manifest(52,A,now+300)
 elseif kind=="base" then files[D.."/manifest.txt"]=manifest(53,B,now+300)
 elseif kind=="expiry" then files[D.."/manifest.txt"]=manifest(53,A,now)
 elseif kind=="signature" then sigOK=false
 elseif kind=="payload" then files[D.."/payload.txt"]="return 12\n"
 elseif kind=="baseline" then files[BASELINE]="altered"
 elseif kind=="backup" then files[D.."/backup-main.txt"]="altered"
 elseif kind=="state" then files[D.."/state.txt"]="invalid"
 elseif kind=="activation" then files[D.."/activated.txt"]="invalid" end
 assert(not attempt() and calls==0 and files[TARGET]==original,kind)
end
-- A later sequence is permissible only when the signed base matches the active hash.
reset(55,A);assert(attempt() and state().highest==55)
reset(55,B);assert(not attempt() and calls==0)
-- Fault injection before and after each atomic put. Preserve the referenced backup
-- and the high-water sequence; an unresolved write cannot be called a completed install.
for at=1,4 do
 for _,when in ipairs({"before","after"}) do
  reset();failAt=at;failWhen=when
  assert(not attempt(),at..when)
  failAt=nil
  local s=state()
  local completed=at==4 and when=="after"
  local reserved=at>2 or (at==2 and when=="after")
  assert(s.highest==(reserved and 53 or 52),at..when)
  assert(findBackup(D,s.backup)~=nil and files[D.."/backup-main.txt"]==previous,at..when)
  if completed then
   assert(ready(D).active==C)
  elseif not reserved then
   assert(ready(D).active==A)
  else
   assert(not pcall(ready,D) and not attempt())
   recover(false)
   assert(ready(D).active==A and state().highest==53)
   -- A reserved sequence cannot be replayed after recovering the original bytes.
   local writes=calls;assert(not attempt() and calls==writes)
  end
 end
end
-- Inject faults into each durable checkpoint of explicit rollback as well.
for at=1,3 do
 for _,when in ipairs({"before","after"}) do
  reset();assert(attempt());calls=0;failAt=at;failWhen=when
  assert(not pcall(recover,false))
  failAt=nil
  local s=state();assert(s.highest==53 and findBackup(D,s.backup))
  if at==1 and when=="before" then assert(ready(D).active==C)
  elseif at==3 and when=="after" then assert(ready(D).active==A)
  else assert(not pcall(ready,D)) end
  recover(false);assert(ready(D).active==A and state().highest==53)
 end
end
-- Explicit rollback restores recorded bytes but never lowers the sequence.
reset();assert(attempt());recover(false)
assert(ready(D).active==A and state().highest==53)
local writes=calls;assert(not attempt() and calls==writes)
-- Future bridge: candidate must still be signed for the restored active base.
files[D.."/manifest.txt"]=manifest(54,A,now+300)
assert(attempt() and ready(D).active==C and state().highest==54)
print("OK: actual Lua transaction, both backup slots, 14 injected write interruptions, explicit rollback, fail-closed metadata checks and sequence reservation")
'''
runner = next(shutil.which(x) for x in ("luajit", "texlua", "lua") if shutil.which(x))
with tempfile.TemporaryDirectory() as tmp:
    path = Path(tmp) / "transaction.lua"
    path.write_text(setup + transaction + checks)
    subprocess.run([runner, str(path)], check=True, timeout=20)

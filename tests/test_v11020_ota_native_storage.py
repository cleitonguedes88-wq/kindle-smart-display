"""Run the current embedded native lock/write code on disposable Linux files.

Real flock, open, fsync, read, write and rename on a host filesystem.
Inject syscall failures (not actual NAND power loss or FAT behavior).
The LuaFileSystem-compatible stat adapter is only for this host test.
"""
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

src = (Path(__file__).resolve().parents[1]/"ksd-main.lua").read_text()
service = re.search(r'local revised=\[=====\[(.*?)\]=====\]', src, re.S).group(1)
# Execute the active service, including the exact signed migration patches.
for before, after in re.findall(r'replaceOnce\(\[======\[(.*?)\]======\],\[======\[(.*?)\]======\]\)', src, re.S):
    assert service.count(before) == 1
    service = service.replace(before, after, 1)
native = service[service.index("local NativeLock="):service.index("local function unhex(")]
setup = r'''
local real=require("ffi")
assert(real.os=="Linux" and real.arch=="x64","host test requires Linux x64")
real.cdef[[int getpid(void); int chmod(const char *path,unsigned int mode); int getuid(void); int mkdir(const char *path,unsigned int mode); int rmdir(const char *path);]]
local C=real.C
local root=assert(arg[1])
assert(root:match("^/[%w_./%-]+$"))
local ok,lfs=pcall(require,"lfs")
if not ok then
 -- CI only installs LuaJIT. Use GNU stat for the same identity fields.
 -- Resolve /proc/self/fd against the Lua process, not the stat subprocess.
 local pid=tostring(tonumber(C.getpid()))
 local function attrs(path,field,follow)
  assert(path:match("^/[%w_./%-]+$"),"unexpected test path")
  path=path:gsub("^/proc/self/fd/","/proc/"..pid.."/fd/")
  local p=assert(io.popen("LC_ALL=C stat "..(follow and "-L " or "").."-c '%f %d %i %h' -- '"..path.."' 2>&1"))
  local s=p:read("*a");p:close()
  local mode,dev,ino,nlink=s:match("^(%x+) (%d+) (%d+) (%d+)%s*$")
  if not mode then
   return nil,s,s:find("No such file or directory",1,true) and 2 or 13
  end
  local types={[4]="directory",[8]="file",[10]="link"}
  local a={mode=types[math.floor(tonumber(mode,16)/4096)] or "other",
    dev=tonumber(dev),ino=tonumber(ino),nlink=tonumber(nlink)}
  return field and a[field] or a
 end
 lfs={attributes=function(p,f)return attrs(p,f,true)end,
      symlinkattributes=function(p,f)return attrs(p,f,false)end}
end
local failure,seen,counts,live
local function mkdir(p)return C.mkdir(p,448)==0 end
local function rmdir(p)return C.rmdir(p)==0 end
lfs.mkdir=mkdir;lfs.rmdir=rmdir
local wrapped=setmetatable({}, {__index=function(_,name)
 return function(...)
  counts[name]=(counts[name] or 0)+1
  if failure==name..":"..counts[name] then
   seen=true
   return -1
  end
  return C[name](...)
 end
end})
local ffi=setmetatable({C=wrapped},{__index=real})
local realRequire=require
local function require(n) if n=="ffi" then return ffi end return realRequire(n) end
local function bytes(p)
 local f=io.open(p,"rb");if not f then return nil end
 local v=f:read("*a");f:close();return v
end
local function set(p,s)
 local f=assert(io.open(p,"wb"));assert(f:write(s));assert(f:close())
end
local function reset(case)
 local d=root.."/"..case
 assert(os.execute("mkdir '"..d.."'"))
 local lock=d.."/lock";local dest=d.."/payload.txt"
 set(lock,"");set(dest,"original")
 failure=nil;seen=false;counts={};live=true
 return d,lock,dest,dest..".ksd-141-tmp"
end
'''
checks = r'''
-- Two distinct cooperative lock instances must exclude one another.
do
 local d,p,dest=reset("lock")
 local a,b=NativeLock.new(p,lfs),NativeLock.new(p,lfs)
 assert(a.acquire() and a.held() and not b.acquire())
 a.release();assert(not a.held() and b.acquire());b.release()
 assert(a.acquire())
 assert(NativePut.put(dest,"replacement",lfs,a.held,false))
 assert(bytes(dest)=="replacement")
 a.release();assert(bytes(p)=="")
end
-- Each fault executes real native code; only the specified syscall fails.
-- A failure before rename preserves the original; one after rename must
-- return failure, even if the replacement is readable at that moment.
local cases={
 {"dir-open","open:1",false},
 {"directory-sync","fsync:1",false},
 {"create","openat:1",false},
 {"write","write:1",false},
 {"file-sync","fsync:2",false},
 {"readback","read:1",false},
 {"temp-dir-sync","fsync:3",false},
 {"rename","renameat:1",false},
 {"commit-dir-sync","fsync:4",true},
 {"final-readback","read:3",true},
}
for _,case in ipairs(cases)do
 local d,p,dest,tmp=reset(case[1])
 failure=case[2]
 local good=pcall(NativePut.put,dest,"replacement",lfs,function()return live end,false)
 assert(seen and not good,case[1])
 assert(bytes(dest)==(case[3] and "replacement" or "original"),case[1])
end
-- Real host permissions (not simulated) when running as an unprivileged user.
do
 assert(tonumber(C.getuid())~=0,"run host checks unprivileged")
 local d,p,dest=reset("permissions")
 assert(C.chmod(d,365)==0) -- 0555
 local good=pcall(NativePut.put,dest,"replacement",lfs,function()return true end,false)
 assert(C.chmod(d,448)==0) -- 0700, restore for cleanup
 assert(not good and bytes(dest)=="original")
end
-- A temporary orphan for the active file must not be erased or reused.
-- Only authenticated disposable staging callers opt in to quarantine.
do
 local d,p,dest,tmp=reset("orphan")
 set(tmp,"partial previous attempt")
 assert(not pcall(NativePut.put,dest,"replacement",lfs,function()return true end,false))
 assert(bytes(dest)=="original" and bytes(tmp)=="partial previous attempt")
 assert(NativePut.put(dest,"replacement",lfs,function()return true end,true))
 assert(bytes(dest)=="replacement" and bytes(tmp)==nil)
 assert(bytes(tmp..".recovery-1")=="partial previous attempt")
end
do
 local d,p,dest,tmp=reset("slots")
 set(tmp,"partial")
 for i=1,16 do set(tmp..".recovery-"..i,"keep "..i)end
 assert(not pcall(NativePut.put,dest,"replacement",lfs,function()return true end,true))
 assert(bytes(dest)=="original" and bytes(tmp)=="partial")
 for i=1,16 do assert(bytes(tmp..".recovery-"..i)=="keep "..i)end
end
-- Reject unsafe file identities, including symlink and hardlink destination.
for _,kind in ipairs({"symlink","hardlink"})do
 local d,p,dest,tmp=reset(kind)
 assert(os.remove(dest))
 set(d.."/protected","keep")
 local mode=kind=="symlink" and "-s" or ""
 assert(os.execute("ln "..mode.." '"..d.."/protected' '"..dest.."'"))
 assert(not pcall(NativePut.put,dest,"replacement",lfs,function()return true end,false))
 assert(bytes(d.."/protected")=="keep" and bytes(tmp)==nil)
end
-- Lost cooperative lock cannot start replacing data.
do
 local d,p,dest,tmp=reset("lostlock")
 assert(not pcall(NativePut.put,dest,"replacement",lfs,function()return false end,false))
 assert(bytes(dest)=="original" and bytes(tmp)==nil)
end
print("OK: real Linux file replacement/exclusion/permissions; ten injected native failures, orphan staging, exhausted quarantine, unsafe identity and lost lock")
'''
# Test the actual marker file functions on host files, including interrupted
# mkdir/rename/claim states. Only the directory and record codec are doubles.
marker = service[service.index("  local function readMarker()"):service.index("  local held,interrupted,saved,original,wrapped")]
orchestration = service[service.index("local Seamless="):service.index("local seamless\nlocal localQuery")]
marker_setup = r''' 
local DIR=root.."/handoff";local FILE=DIR.."/handoff.txt"
local Rec={pack=function()return "synthetic record" end}
local identity={measure=function()return {}end}
'''
marker_checks = r'''
local function checkBlocked(expectedKind)
 local raw,kind=readMarker()
 assert(kind==expectedKind)
 local started,consumed,notices=0,0,0
 local env={readMarker=readMarker,record={unpack=function(r)
   if r=="synthetic record" then return {},{} end
  end},identity={transition=function()return true end},
  measure=function()return {}end,originGone=function()return true end,
  safe=function()return true end,consume=function(r)consumed=consumed+1;return consume(r)end,
  notice=function()notices=notices+1 end,acquire=function()return true end,
  renderer=function()started=started+1;error("must not begin new query")end}
 local native={idle=function()return true end,verify=function()return false end,
  phase=function()error("must not change OTA phase")end}
 Seamless.new(native,env).check()
 assert(started==0 and consumed==0 and notices==1)
end
assert(select(2,readMarker())=="absent")
assert(writeMarker({}) and readMarker()=="synthetic record")
assert(consume("wrong")==false and bytes(FILE)=="synthetic record")
assert(consume("synthetic record") and select(2,readMarker())=="absent")
-- Crash during writing the marker leaves the pending directory.
assert(mkdir(DIR));set(DIR.."/handoff.tmp","partial")
checkBlocked("blocked");assert(bytes(DIR.."/handoff.tmp")=="partial")
assert(os.remove(DIR.."/handoff.tmp") and rmdir(DIR))
-- Corrupt, truncated or oversized data cannot authorize a query/restart.
for _,v in ipairs({"", "unrecognized", string.rep("x",513)})do
 assert(mkdir(DIR));set(FILE,v)
 checkBlocked(v=="unrecognized" and "present" or "blocked")
 assert(bytes(FILE)==v);assert(os.remove(FILE) and rmdir(DIR))
end
-- A previously claimed marker is not consumed twice, even with exact bytes.
assert(writeMarker({}));assert(mkdir(DIR.."/claimed"))
assert(not consume("synthetic record") and bytes(FILE)=="synthetic record")
assert(os.remove(FILE));checkBlocked("blocked")
assert(rmdir(DIR.."/claimed") and rmdir(DIR))
-- A symlink must never be interpreted as ordinary marker data.
assert(mkdir(DIR));set(root.."/unrelated","keep")
assert(os.execute("ln -s '"..root.."/unrelated' '"..FILE.."'"))
checkBlocked("blocked");assert(bytes(root.."/unrelated")=="keep")
assert(os.remove(FILE) and rmdir(DIR))
print("OK: real handoff marker I/O; incomplete, oversized, unrecognized, symlink and interrupted claim remain blocked")
'''

runner = next(shutil.which(x) for x in ("luajit", "texlua") if shutil.which(x))
with tempfile.TemporaryDirectory(prefix="ksd-native-storage-") as tmp:
    path = Path(tmp)/"test.lua"
    path.write_text(setup+native+checks+marker_setup+marker+orchestration+marker_checks)
    subprocess.run([runner,str(path),tmp],check=True,timeout=60)

"""Actual host process death and OS-enforced write limit on disposable data.

No device access, global disk filling, host mount or power interruption.
Optional real ENOSPC is restricted to a private user/mount namespace.
Linux x64 host only; real FAT/ARM durability is not asserted.
"""
from pathlib import Path
import re
import os
import sys
import resource
import shutil
import signal
import subprocess
import tempfile

src=(Path(__file__).resolve().parents[1]/"ksd-main.lua").read_text()
service=re.search(r'local revised=\[=====\[(.*?)\]=====\]',src,re.S).group(1)
for eq in ("======","======="):
    pat=r'replaceOnce\(\['+eq+r'\[(.*?)\]'+eq+r'\],\['+eq+r'\[(.*?)\]'+eq+r'\]\)'
    for before,after in re.findall(pat,src,re.S):
        assert service.count(before)==1
        service=service.replace(before,after,1)
native=service[service.index("local NativeLock="):service.index("local function unhex(")]
setup=r'''
local real=require("ffi")
assert(real.os=="Linux" and real.arch=="x64")
real.cdef[[int getpid(void);int kill(int pid,int sig);]]
local C=real.C
local root,mode,event,edge=assert(arg[1]),assert(arg[2]),arg[3],arg[4]
assert(root:match("^/[%w_./%-]+$"))
local ok,lfs=pcall(require,"lfs")
if not ok then
 local pid=tostring(tonumber(C.getpid()))
 local function attrs(path,field,follow)
  assert(path:match("^/[%w_./%-]+$"))
  path=path:gsub("^/proc/self/fd/","/proc/"..pid.."/fd/")
  local p=assert(io.popen("LC_ALL=C stat "..(follow and "-L " or "").."-c '%f %d %i %h' -- '"..path.."' 2>&1"))
  local s=p:read("*a");p:close()
  local m,d,i,n=s:match("^(%x+) (%d+) (%d+) (%d+)%s*$")
  if not m then return nil,s,s:find("No such file or directory",1,true) and 2 or 13 end
  local a={mode=({[4]="directory",[8]="file",[10]="link"})[math.floor(tonumber(m,16)/4096)] or "other",
   dev=tonumber(d),ino=tonumber(i),nlink=tonumber(n)}
  return field and a[field] or a
 end
 lfs={attributes=function(p,f)return attrs(p,f,true)end,symlinkattributes=function(p,f)return attrs(p,f,false)end}
end
local counts={}
local function checkpoint(name,edgeNow)
 if mode=="kill" and event==name..":"..counts[name] and edge==edgeNow then
  -- Signal only this disposable test process, never any other PID.
  io.stdout:write("checkpoint "..event.." "..edge.."\n");io.stdout:flush()
  assert(C.kill(C.getpid(),9)==0)
  error("SIGKILL unexpectedly returned")
 end
end
local wrapped=setmetatable({}, {__index=function(_,name)
 return function(...)
  counts[name]=(counts[name] or 0)+1
  checkpoint(name,"before")
  local result=C[name](...)
  if mode=="space" and name=="write" and tonumber(result)<0 then
   assert(real.errno()==28,"expected ENOSPC")
   print("ENOSPC 28")
  end
  checkpoint(name,"after")
  return result
 end
end})
local ffi=setmetatable({C=wrapped},{__index=real})
local realRequire=require
local function require(name)if name=="ffi" then return ffi end return realRequire(name)end
'''
body=r'''
local lock=NativeLock.new(root.."/lock",lfs)
local dest=root.."/payload.txt"
local data=string.rep("a",(mode=="space" or mode=="space-quarantine") and 49152 or 131072)
if mode=="kill" then
 lock.withLock(function()assert(NativePut.put(dest,data,lfs,lock.held,false))end)
 error("checkpoint was not reached")
elseif mode=="probe" then
 assert(lock.acquire() and lock.held());lock.release()
elseif mode=="reject" then
 local ok,e=pcall(lock.withLock,function()return NativePut.put(dest,data,lfs,lock.held,false)end)
 assert(not ok and tostring(e):find("interrupted temporary exists",1,true))
elseif mode=="quarantine" or mode=="space-quarantine" then
 assert(lock.withLock(function()return NativePut.put(dest,data,lfs,lock.held,true)end))
elseif mode=="limit" or mode=="space" then
 local ok,e=pcall(lock.withLock,function()return NativePut.put(dest,data,lfs,lock.held,false)end)
 assert(not ok and tostring(e):find("write failed",1,true))
elseif mode=="success" then
 assert(lock.withLock(function()return NativePut.put(dest,data,lfs,lock.held,false)end))
else error("unknown test mode") end
'''
runner=next(shutil.which(x) for x in ("luajit","texlua") if shutil.which(x))
original=b"previous complete file"
replacement=b"a"*131072
def limit_file_only():
    # Restrict only the spawned process. This is EFBIG/short write, not ENOSPC.
    resource.setrlimit(resource.RLIMIT_FSIZE,(32768,32768))
    signal.signal(signal.SIGXFSZ,signal.SIG_IGN)
with tempfile.TemporaryDirectory(prefix="ksd-process-test-") as tmp:
    root=Path(tmp)
    lua=root/"test.lua";lua.write_text(setup+native+body)
    def new_case(name):
        case=root/name;case.mkdir()
        (case/"lock").write_bytes(b"")
        (case/"payload.txt").write_bytes(original)
        return case
    def run(case,mode,*extra,limited=False,check=True):
        return subprocess.run([runner,str(lua),str(case),mode,*extra],
                              capture_output=True,text=True,timeout=15,check=check,
                              preexec_fn=limit_file_only if limited else None)
    cases=[
        ("empty","openat:1","after",False,0),
        ("written","write:1","after",False,len(replacement)),
        ("file_sync","fsync:2","after",False,len(replacement)),
        ("pre_rename","renameat:1","before",False,len(replacement)),
        ("post_rename","renameat:1","after",True,None),
        ("post_commit_sync","fsync:4","after",True,None),
    ]
    for name,event,edge,renamed,temp_size in cases:
        case=new_case(name)
        target=case/"payload.txt";staging=case/"payload.txt.ksd-141-tmp"
        killed=run(case,"kill",event,edge,check=False)
        assert killed.returncode==-signal.SIGKILL and f"checkpoint {event} {edge}" in killed.stdout,(name,killed.returncode,killed.stdout,killed.stderr)
        assert target.read_bytes()==(replacement if renamed else original),name
        # Kernel releases a dead process's cooperative lock. No forced unlock.
        run(case,"probe")
        assert (case/"lock").read_bytes()==b""
        if temp_size is not None:
            saved=staging.read_bytes()
            assert len(saved)==temp_size and saved==replacement[:temp_size],name
            run(case,"reject")
            assert target.read_bytes()==original and staging.read_bytes()==saved
            # This disposable test target models authenticated staging only.
            run(case,"quarantine")
            assert target.read_bytes()==replacement and not staging.exists()
            assert (case/"payload.txt.ksd-141-tmp.recovery-1").read_bytes()==saved
        else:
            assert not staging.exists()
        print("OK: real child interruption",name)
    case=new_case("file_limit")
    target=case/"payload.txt";staging=case/"payload.txt.ksd-141-tmp"
    run(case,"limit",limited=True)
    assert target.read_bytes()==original
    assert staging.read_bytes()==replacement[:32768]
    run(case,"probe");run(case,"reject")
    run(case,"quarantine")
    assert target.read_bytes()==replacement and not staging.exists()
    assert (case/"payload.txt.ksd-141-tmp.recovery-1").read_bytes()==replacement[:32768]
    print("OK: real OS-enforced short write/file-size limit, original preserved, lock released, exact staging recovery")

    # Real ENOSPC in a new, tiny tmpfs owned only by an unprivileged user/mount
    # namespace. Never fill the host filesystem, even when isolation is absent.
    # The mandatory process and file-size tests above run everywhere on Linux.
    mount=shutil.which("mount")
    unmount=shutil.which("umount")
    unshare=shutil.which("unshare")
    if mount and unmount and unshare:
        volume=root/"isolated"
        volume.mkdir()
        namespace=[unshare,"--user","--map-root-user","--mount","--propagation","private","sh","-c"]
        mount_options="size=96k,uid=0,gid=0,nosuid,nodev,noexec"
        probe=subprocess.run(namespace+[
            'set -eu; "$1" --no-mtab -t tmpfs -o "$3" tmpfs "$4"; "$2" --no-mtab "$4"',
            "ksd-probe",mount,unmount,mount_options,str(volume)],
            capture_output=True,text=True,timeout=15)
        if probe.returncode==0:
            helper=root/"space.py"
            helper.write_text(r'''
import os, subprocess, sys
from pathlib import Path
runner,lua,volume,mount=sys.argv[1:]
root=Path(volume);target=root/"payload.txt";staging=root/"payload.txt.ksd-141-tmp"
old=b"previous complete file";new=b"a"*49152
assert 0<os.statvfs(root).f_blocks*os.statvfs(root).f_frsize<=98304
(root/"lock").write_bytes(b"");target.write_bytes(old)
# A disposable reservation consumes 64 KiB of this 96 KiB volume only.
reserve=root/"reservation"
with reserve.open("wb") as f:
 f.write(b"r"*65536);f.flush();os.fsync(f.fileno())
def run(mode):
 return subprocess.run([runner,lua,str(root),mode],capture_output=True,text=True,check=True,timeout=15)
failure=run("space")
assert "ENOSPC 28" in failure.stdout,failure.stdout
assert os.statvfs(root).f_bavail==0 and target.read_bytes()==old
partial=staging.read_bytes()
assert 0<len(partial)<len(new) and partial==new[:len(partial)]
run("probe");run("reject")
assert target.read_bytes()==old and staging.read_bytes()==partial
# Release only the test reservation; leave the partial evidence untouched.
reserve.unlink()
assert os.statvfs(root).f_bavail>0
assert target.read_bytes()==old and staging.read_bytes()==partial
run("space-quarantine")
assert target.read_bytes()==new and not staging.exists()
assert (root/"payload.txt.ksd-141-tmp.recovery-1").read_bytes()==partial
print("OK: actual ENOSPC in isolated 96 KiB tmpfs, original and evidence preserved, retry after space restored")
''')
            shell='''set -eu
"$1" --no-mtab -t tmpfs -o "$3" tmpfs "$4"
trap '"$2" --no-mtab "$4"' EXIT
"$5" "$6" "$7" "$8" "$4" "$1"
'''
            result=subprocess.run(namespace+[shell,"ksd-enospc",mount,unmount,mount_options,str(volume),
                sys.executable,str(helper),runner,str(lua)],capture_output=True,text=True,timeout=40)
            assert result.returncode==0,(result.stdout,result.stderr)
            print(result.stdout,end="")
        else:
            print("SKIP isolated ENOSPC: unprivileged private mount unavailable; mandatory OS file-limit and interruption tests passed")
    else:
        print("SKIP isolated ENOSPC: namespace/mount tools unavailable")

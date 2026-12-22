"""Exercise real pairing parser, bounded response logic, and native staging replacement with FFI doubles."""
from pathlib import Path
import re, tempfile, subprocess, hashlib, shutil
root=Path(__file__).resolve().parents[1]
src=(root/'ksd-main.lua').read_text()
# Independent fingerprints from the audited original RC1 implementation.
# Exact same comparisons as the former source-to-source checks, without a local external file.
reference_hashes = {'authenticate': '92c14ff6c5493d4ba63c8914b46badf6e259e51d7ea5115d6065a907f0b3e2a9', 'verifyPayload': '3a4b9eeda27035d6424be8a5b879dfd24967f3454ef86a6f157773086943cfb2', 'install': '7674337b507942383b3d5ef71ac83c55d0479ebb912a192935faf080777e551a', 'recover': '82a6d5759a511a0e848582ed4b9bb50c6f8f8286ad612c1055e170ef029b64dd', 'ready': 'ecb7aa33bbbe2cc227fee803d3962781446ebaf05f39d88631f3d6ef2a166086', 'parseManifest': '14c4857091db5501e71aa6660cfb0f685f4e11a28e751b88ae5bfdc30c9e5319', 'saveState': 'c7d2404a4a1de27d199bbcbd327f22d3d502d3af96100230f1d30a323f461e80', 'stageBackup': '236f6df90b491b595011aec053bb085bc41e484e0ce5d48cd970a6373f866ede', 'seamlessCommitted': '8d0caa9062522089428585cc7644c08bcbfb82add37fafe7a69d20bd34d838cf'}
embedded=re.search(r'local bytes=\[====\[(.*?)\]====\]',src,re.S).group(1)
new=embedded
assert hashlib.sha256(new.encode()).hexdigest()=='deb1f116f5278ac7c47becb9d7a7e5ec81c6f86c9c7f312a32d0a0edd10d8327'
assert hashlib.sha256(new.encode()).hexdigest() in src
for name,expected in reference_hashes.items():
    pattern=rf'^local function {name}\([^\n]*\)\n.*?^end$'
    assert hashlib.sha256(re.search(pattern,new,re.M|re.S).group().encode()).hexdigest()==expected,name
assert new.count('put(d.."/manifest.txt",msg,true); put(d.."/manifest.sig",sig,true); put(d.."/payload.txt",payload,true)')==2
assert 'return read(inbox.."/"..name,limit)' in new and 'local payload=assert(fetch("ksd-main.lua",m.size))' in new
assert 'settings:saveSetting("SSH_allow_no_password",false)' in src
assert 'settings:saveSetting("SSH_key_only_auth",true)' in src
assert 'settings:saveSetting("SSH_autostart",false)' in src
assert 'BEGIN OPENSSH PRIVATE KEY' not in src and '@PUBLIC_KEY@' not in src
def nested(name):
    return re.search(r'^    local function '+name+r'\([^\n]*\)\n.*?^    end$',src,re.M|re.S).group()
pair_test='''local closed=0
local fakePayload="ecdsa-sha2-nistp256 AAAA ksd-kindle\\n"
local scenario="ok"
package.loaded.socket=nil;package.preload.socket=function()return {tcp=function()return {
  settimeout=function()return 1 end,
  connect=function(_,ip,port) assert(ip=="192.168.0.7" and port==8765);return scenario~="connect" end,
  close=function()closed=closed+1 end,
  receive=function(_,limit)
    assert(limit==513)
    if scenario=="oversize" then return string.rep("a",513) end
    if scenario=="timeout" then return nil,"timeout",fakePayload end
    if scenario=="bad" then return nil,"closed","command=malicious-key" end
    return nil,"closed",fakePayload
  end} end} end
local function hash(s)assert(s==fakePayload);return "a1b2c3d4e5f67890" end
'''
pair_test+='\n'+nested('validPairing')+'\n'+nested('receiveKey')+'''
local ip,code=validPairing("192.168.0.7 A1B2C3D4E5F67890")
assert(ip=="192.168.0.7" and code=="a1b2c3d4e5f67890")
for _,v in ipairs({"8.8.8.8 a1b2c3d4e5f67890","192.168.0.256 a1b2c3d4e5f67890","192.168.0.7 abc","192.168.00.7 a1b2c3d4e5f67890","192.168.0.7 a1b2c3d4e5f67890 x"})do assert(not validPairing(v)) end
assert(receiveKey(ip,code,hash)==fakePayload)
assert(not pcall(receiveKey,ip,"0000000000000000",hash))
for _,s in ipairs({"oversize","timeout","bad","connect"}) do scenario=s;assert(not pcall(receiveKey,ip,code,hash))end
assert(closed==6)
print("OK pairing: local address, digest, bounded bytes, invalid key, timeout, close")
'''
native=new[new.index('local NativePut='):new.index('local function unhex(')]
fake=r'''
local fs,fd={},{};local serial=1;local lastfd=5
local failSync=false;local failRename=false;local held=true
local function node(path,mode,bytes)
 serial=serial+1;fs[path]={mode=mode,dev=1,ino=serial,nlink=1,data=bytes or ""};return fs[path]
end
local function reset()fs={};fd={};node("/root","directory");node("/root/stage","directory");held=true;failSync=false;failRename=false end
local function resolve(path)
 local num,tail=path:match("^/proc/self/fd/(%d+)(.*)$")
 if num then local f=fd[tonumber(num)];return f and f.path..tail or "" end
 return path
end
local lfs={}
function lfs.symlinkattributes(path,key)
 local o=fs[resolve(path)];if not o then return nil,"missing",2 end
 if key then return o[key] end;return {mode=o.mode,dev=o.dev,ino=o.ino,nlink=o.nlink,size=#o.data}
end
lfs.attributes=lfs.symlinkattributes
local C={}
local function alloc(path)
 lastfd=lastfd+1;fd[lastfd]={path=path,pos=0};return lastfd
end
function C.open(path,flags) if not fs[path] then return -1 end;return alloc(path) end
function C.openat(dir,leaf,flags,...)
 local p=fd[dir].path.."/"..leaf
 if flags%2==1 then if fs[p] then return -1 end;node(p,"file") elseif not fs[p] then return -1 end
 return alloc(p)
end
function C.close(i) assert(fd[i]);fd[i]=nil;return 0 end
function C.fsync(i) assert(fd[i]);return failSync and -1 or 0 end
function C.write(i,p,n) local f=fd[i];local o=fs[f.path];o.data=o.data..p.s:sub(p.o+1,p.o+n);return n end
function C.read(i,b,n) local f=fd[i];local o=fs[f.path];local s=o.data:sub(f.pos+1,f.pos+n);b.s=s;f.pos=f.pos+#s;return #s end
function C.renameat(d,a,d2,b)
 if failRename then return -1 end
 local p,q=fd[d].path.."/"..a,fd[d2].path.."/"..b;assert(fs[p]);fs[q]=fs[p];fs[p]=nil;return 0
end
local ptr={__add=function(a,o)return setmetatable({s=a.s,o=a.o+o},getmetatable(a))end}
package.loaded.ffi=nil;package.preload.ffi=function() return {os="Linux",arch="x64",C=C,cdef=function()end,
 cast=function(_,s)return setmetatable({s=s,o=0},ptr)end,new=function()return {}end,
 string=function(b,n)return b.s:sub(1,n)end} end
'''
native_test=fake+native+r'''
local p="/root/stage/payload.txt";local temp=p..".ksd-141-tmp";local a=temp..".recovery-1"
local function put(q)return NativePut.put(p,"new data",lfs,function()return held end,q)end
reset();node(p,"file","old");node(temp,"file","abandoned")
assert(not pcall(put,false));assert(fs[p].data=="old" and fs[temp].data=="abandoned" and not fs[a])
assert(put(true));assert(fs[p].data=="new data" and not fs[temp] and fs[a].data=="abandoned")
reset();node(p,"file","old");node(temp,"file","abandoned");node(a,"file","preserved")
assert(put(true));assert(fs[a].data=="preserved" and fs[temp..".recovery-2"].data=="abandoned")
reset();node(p,"file","old");node(temp,"link","bad");assert(not pcall(put,true));assert(fs[p].data=="old")
reset();node(p,"file","old");node(temp,"file","abandoned");held=false
assert(not pcall(put,true));assert(fs[temp].data=="abandoned")
reset();node(p,"file","old");node(temp,"file","abandoned");failSync=true
assert(not pcall(put,true));assert(fs[p].data=="old" and fs[temp].data=="abandoned")
reset();node(p,"file","old");node(temp,"file","abandoned");failRename=true
assert(not pcall(put,true));assert(fs[p].data=="old" and fs[temp].data=="abandoned")
print("OK native staging: quarantine preserves bytes, no overwrite, unsafe temp, lock, fsync and rename failure")
'''
runner=next(shutil.which(x) for x in ('luajit','texlua','lua') if shutil.which(x))
with tempfile.TemporaryDirectory() as t:
    for name,code in [('pair',pair_test),('native',native_test)]:
        p=Path(t)/f'{name}.lua';p.write_text(code)
        subprocess.run([runner,str(p)],check=True,timeout=15)
print("OK preserved authentication, state, recovery and installation functions; embedded service exact")

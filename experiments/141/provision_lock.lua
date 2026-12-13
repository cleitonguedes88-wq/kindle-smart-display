-- Experimental bootstrap of a persistent, empty cooperative lock inode.
-- Requires preflight authorization supplied by caller. Never truncates/unlinks.
-- Do not call from an automatic startup path or with arbitrary UI paths.
local ffi=require("ffi")
assert(ffi.os=="Linux")
local flags=({arm={dir=16384,nofollow=32768},x64={dir=65536,nofollow=131072}})[ffi.arch]
assert(flags,"unsupported architecture")
ffi.cdef[[
int open(const char *pathname,int flags,...);
int openat(int dirfd,const char *pathname,int flags,...);
int close(int fd);
int fsync(int fd);
]]
local C=ffi.C
local M={}
local CLOEXEC=524288
local NAME="transition-141.lock"
local function same(a,b,mode)
    return type(a)=="table" and type(b)=="table" and a.mode==mode and b.mode==mode and
        type(a.dev)=="number" and type(a.ino)=="number" and a.ino>0 and a.dev==b.dev and a.ino==b.ino
end
function M.provision(dir,lfs,authorize)
    assert(type(dir)=="string" and dir:sub(1,1)=="/" and dir:sub(-1)~="/" and not dir:find("//",1,true) and not dir:find("%c"),"bad directory")
    local function ancestors()
        local prefix=""
        for part in dir:gmatch("[^/]+")do
            assert(part~="." and part~="..","bad component")
            prefix=prefix.."/"..part
            assert(lfs.symlinkattributes(prefix,"mode")=="directory","unsafe ancestor")
        end
        return lfs.symlinkattributes(dir)
    end
    assert(type(authorize)=="function" and authorize()==true,"preflight required")
    local before=ancestors()
    local d=C.open(dir,flags.dir+flags.nofollow+CLOEXEC)
    assert(d>=0,"directory open failed")
    local f
    local prefix="/proc/self/fd/"..tonumber(d)
    local function guard()
        assert(same(before,ancestors(),"directory") and same(before,lfs.attributes(prefix),"directory"),"directory changed")
    end
    local function info()
        local a,_,errno=lfs.symlinkattributes(prefix.."/"..NAME)
        if not a then assert(errno==2,"unknown lock path");return nil end
        assert(a.mode=="file" and a.nlink==1 and a.size==0,"unexpected lock file")
        return a
    end
    local ok,result=pcall(function()
        guard()
        assert(C.fsync(d)==0,"directory fsync unsupported")
        local existing=info()
        assert(authorize()==true,"preflight changed")
        guard()
        if existing then
            f=C.openat(d,NAME,2+flags.nofollow+CLOEXEC)
        else
            f=C.openat(d,NAME,2+64+128+flags.nofollow+CLOEXEC,ffi.new("int",384))
        end
        if f<0 then f=nil;error("exclusive open failed; retry after review",0) end
        local a=lfs.attributes("/proc/self/fd/"..tonumber(f))
        assert(same(a,info(),"file") and a.nlink==1 and a.size==0,"lock identity changed")
        if existing then assert(same(existing,a,"file"),"existing lock changed") end
        assert(C.fsync(f)==0 and C.fsync(d)==0,"lock synchronization failed")
        guard()
        assert(same(a,info(),"file"),"lock identity changed")
        return existing and "existing" or "created"
    end)
    local fc=true
    if f then fc=C.close(f)==0 end
    local dc=C.close(d)==0
    assert(fc and dc,"close failed")
    if not ok then error(result,0) end
    return result
end
return M

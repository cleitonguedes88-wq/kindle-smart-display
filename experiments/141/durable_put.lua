-- Experimental Linux file replacement; not an installed OTA adapter.
-- Caller supplies a trusted, canonical directory and a live cooperative lock.
-- No automatic cleanup of an interrupted transaction. Never touch legacy
-- .ksd-tmp files. Failure after rename means uncertain durability, not rollback.
local ffi=require("ffi")
assert(ffi.os=="Linux","unsupported OS")
local flags=({arm={dir=16384,nofollow=32768},x64={dir=65536,nofollow=131072}})[ffi.arch]
assert(flags,"unsupported architecture")
ffi.cdef[[
int open(const char *pathname,int flags,...);
int openat(int dirfd,const char *pathname,int flags,...);
int close(int fd);
int fsync(int fd);
long read(int fd,void *buf,size_t count);
long write(int fd,const void *buf,size_t count);
int renameat(int olddirfd,const char *oldpath,int newdirfd,const char *newpath);
]]
local C=ffi.C
local CLOEXEC=524288
local MAX=1048576
local M={}
local function canonical(path)
    assert(type(path)=="string" and path:sub(1,1)=="/" and path:sub(-1)~="/" and not path:find("//",1,true) and not path:find("%c"),"bad path")
    for part in path:gmatch("[^/]+")do assert(part~="." and part~="..","bad path")end
end
local function same(a,b)
    return type(a)=="table" and type(b)=="table" and a.mode==b.mode
        and type(a.dev)=="number" and type(a.ino)=="number" and a.ino>0
        and a.dev==b.dev and a.ino==b.ino
end
local function regular(a)
    return type(a)=="table" and a.mode=="file" and a.nlink==1 and same(a,a)
end
function M.put(path,data,lfs,held)
    canonical(path)
    assert(type(data)=="string" and #data>0 and #data<=MAX,"invalid bytes")
    assert(type(held)=="function","lock required")
    local dir,name=path:match("^(.*)/([^/]+)$")
    assert(dir and #dir>0 and #name<=180 and name:match("^[A-Za-z0-9_.%-]+$"),"bad leaf")
    local tmp=name..".ksd-141-tmp"
    local function guard()
        assert(held()==true,"lock lost")
    end
    local function ancestors()
        local prefix=""
        for part in dir:gmatch("[^/]+")do
            prefix=prefix.."/"..part
            assert(lfs.symlinkattributes(prefix,"mode")=="directory","unsafe ancestor")
        end
        return assert(lfs.symlinkattributes(dir))
    end
    guard()
    local priorDir=ancestors()
    local d=C.open(dir,flags.dir+flags.nofollow+CLOEXEC)
    assert(d>=0,"directory open failed")
    local t
    local function closeTemp()
        if t~=nil then local fd=t;t=nil;assert(C.close(fd)==0,"temporary close failed")end
    end
    local prefix="/proc/self/fd/"..tonumber(d)
    local function stat(leaf)
        local a,err,errno=lfs.symlinkattributes(prefix.."/"..leaf)
        if not a then assert(errno==2,"path unavailable: "..tostring(err));return nil end
        assert(regular(a),"unsafe file")
        return a
    end
    local function directoryStillSame()
        guard()
        assert(same(priorDir,ancestors()) and same(priorDir,lfs.attributes(prefix)),"directory changed")
    end
    local function readExact(leaf,expected)
        local fd=C.openat(d,leaf,flags.nofollow+CLOEXEC)
        assert(fd>=0,"readback open failed")
        local ok,err=pcall(function()
            local a=lfs.attributes("/proc/self/fd/"..tonumber(fd))
            assert(regular(a) and same(a,stat(leaf)),"readback identity mismatch")
            local chunks,n={},0
            local buf=ffi.new("uint8_t[8192]")
            while true do
                local r=tonumber(C.read(fd,buf,math.min(8192,#expected+1-n)))
                assert(r>=0,"readback failed")
                if r==0 then break end
                n=n+r
                assert(n<=#expected,"readback too long")
                chunks[#chunks+1]=ffi.string(buf,r)
            end
            assert(table.concat(chunks)==expected,"readback mismatch")
        end)
        assert(C.close(fd)==0,"readback close failed")
        if not ok then error(err,0)end
    end
    local ok,err=pcall(function()
        directoryStillSame()
        local before=stat(name)
        assert(stat(tmp)==nil,"interrupted temporary exists; stop")
        -- Check directory fsync support before creating or replacing anything.
        assert(C.fsync(d)==0,"directory fsync unsupported")
        directoryStillSame()
        -- O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC.
        t=C.openat(d,tmp,1+64+128+flags.nofollow+CLOEXEC,ffi.new("int",384))
        if t<0 then t=nil;error("temporary create failed")end
        local created=lfs.attributes("/proc/self/fd/"..tonumber(t))
        assert(regular(created) and same(created,stat(tmp)),"temporary identity mismatch")
        local offset=0
        local ptr=ffi.cast("const uint8_t *",data)
        while offset<#data do
            guard()
            local n=tonumber(C.write(t,ptr+offset,#data-offset))
            assert(n>0 and n<=#data-offset,"write failed")
            offset=offset+n
        end
        assert(C.fsync(t)==0,"file fsync failed")
        closeTemp()
        readExact(tmp,data)
        directoryStillSame()
        local current=stat(name)
        assert((before==nil and current==nil) or same(before,current),"destination changed")
        assert(same(created,stat(tmp)),"temporary changed")
        -- Persist temporary directory entry before committing replacement.
        assert(C.fsync(d)==0,"temporary directory fsync failed")
        directoryStillSame()
        assert(C.renameat(d,tmp,d,name)==0,"rename failed")
        -- On failure here never pretend that the old destination still exists.
        assert(C.fsync(d)==0,"replacement durability uncertain")
        directoryStillSame()
        assert(same(created,stat(name)) and stat(tmp)==nil,"replacement identity mismatch")
        readExact(name,data)
    end)
    local closed,closeErr=pcall(closeTemp)
    local dirClosed=C.close(d)==0
    assert(closed and dirClosed,closeErr or "directory close failed")
    if not ok then error(err,0)end
    return true
end
return M

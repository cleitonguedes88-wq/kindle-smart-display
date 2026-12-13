-- Experimental Linux cooperative lock. Supports ARM32 and x86_64 ABI.
-- Requires a pre-provisioned persistent regular file in a trusted directory.
-- Never creates, truncates, renames, unlinks or writes the file. Not a proof
-- of exclusion of non-cooperative legacy processes.
local ffi=require("ffi")
assert(ffi.os=="Linux","unsupported OS")
local nofollow=({arm=32768,x64=131072})[ffi.arch]
assert(nofollow,"unsupported architecture")
ffi.cdef[[
int open(const char *pathname,int flags,...);
int close(int fd);
int flock(int fd,int operation);
int fcntl(int fd,int cmd,...);
]]
local C=ffi.C
local M={}
local function same(a,b)
    return type(a)=="table" and type(b)=="table" and a.mode=="file" and b.mode=="file" and
        type(a.dev)=="number" and type(a.ino)=="number" and a.ino>0 and
        a.dev==b.dev and a.ino==b.ino and a.nlink==1 and b.nlink==1
end
function M.new(path,lfs)
    assert(type(path)=="string" and path:sub(1,1)=="/" and path:sub(-1)~="/" and not path:find("//",1,true) and not path:find("%c"),"bad path")
    for part in path:gmatch("[^/]+") do assert(part~="." and part~="..","bad path") end
    local function lookup()
        local parent=assert(path:match("^(.*)/[^/]+$"))
        local current=""
        for part in parent:gmatch("[^/]+") do
            current=current.."/"..part
            assert(lfs.symlinkattributes(current,"mode")=="directory","unsafe ancestor")
        end
        local a=lfs.symlinkattributes(path)
        assert(same(a,a),"unsafe lock file")
        return a
    end
    local function fdIdentity(fd)
        return lfs.attributes("/proc/self/fd/"..tonumber(fd))
    end
    local initial=lookup()
    local live
    local function held()
        if not live then return false end
        local ok,value=pcall(function()
            return same(initial,lookup()) and same(initial,fdIdentity(live)) and C.fcntl(live,1)==1
        end)
        return ok and value==true
    end
    local function acquire()
        assert(not live,"lock already held")
        assert(same(initial,lookup()),"lock inode changed")
        -- O_RDWR | O_NOFOLLOW | O_CLOEXEC. No O_CREAT and no O_TRUNC.
        local fd=C.open(path,2+nofollow+524288)
        if fd<0 then return false,"open failed" end
        local ok,err=pcall(function()
            assert(same(initial,fdIdentity(fd)) and same(initial,lookup()),"file identity changed")
            assert(C.fcntl(fd,1)==1,"close-on-exec missing")
            assert(C.flock(fd,2+4)==0,"lock unavailable") -- LOCK_EX|LOCK_NB
            assert(same(initial,fdIdentity(fd)) and same(initial,lookup()),"lock inode changed")
        end)
        if not ok then
            assert(C.close(fd)==0,"close failed after rejection")
            return false,tostring(err)
        end
        live=fd
        return true
    end
    local function release()
        assert(live~=nil,"no lock held")
        local fd=live;live=nil
        assert(C.close(fd)==0,"close failed")
    end
    return {
        acquire=acquire,held=held,release=release,
        withLock=function(fn)
            assert(acquire(),"cannot acquire exclusive cooperative lock")
            local ok,res=pcall(fn)
            local intact=held()
            release()
            assert(intact,"lock identity lost")
            if not ok then error(res,0)end
            return res
        end,
    }
end
return M

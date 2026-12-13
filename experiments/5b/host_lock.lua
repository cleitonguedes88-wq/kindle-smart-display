-- Host-only reference: Linux x86_64 + LuaJIT, NOT Kindle/ARM.
-- Requires a trusted directory and a single persistent lock inode.
-- Never unlink or replace the lock file, even after a crash.
local ffi=require("ffi")
assert(ffi.os=="Linux" and ffi.arch=="x64","unsupported lock ABI")
ffi.cdef[[
    int open(const char *pathname, int flags, ...);
    int flock(int fd, int operation);
    int close(int fd);
]]
local C=ffi.C
local M={}
function M.new(path)
    assert(type(path)=="string" and #path>0 and not path:find("%z"),"invalid path")
    return {
        acquire=function()
            -- Linux x86_64: O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC
            local fd=C.open(path,2+64+131072+524288,ffi.new("int",384))
            if fd<0 then return nil end
            if C.flock(fd,2+4)~=0 then C.close(fd);return nil end
            return {fd=fd,live=true}
        end,
        held=function(h) return type(h)=="table" and h.live==true end,
        release=function(h)
            if type(h)~="table" or not h.live then return false end
            h.live=false
            -- Closing the descriptor releases the kernel lock; no unlink.
            return C.close(h.fd)==0
        end
    }
end
return M

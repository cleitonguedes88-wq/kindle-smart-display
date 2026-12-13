-- Host-only test, scratch file supplied by harness.
local M=dofile("experiments/141/native_lock.lua")
local lfs=require("lfs")
local path=assert(arg[1])
local mode=arg[2]
local a=M.new(path,lfs)
if mode=="blocked" then
    assert(a.acquire()==false and not a.held())
    return
elseif mode=="available" then
    assert(a.acquire() and a.held())
    a.release()
    return
end
local b=M.new(path,lfs)
assert(a.acquire() and a.held())
assert(not b.acquire() and not b.held())
assert(not pcall(a.acquire))
a.release();assert(not a.held())
assert(b.acquire() and b.held());b.release()
assert(a.withLock(function()assert(a.held());return 42 end)==42)
assert(not pcall(a.withLock,function()error("simulated failure")end))
assert(b.acquire());b.release()
assert(not pcall(M.new,path..".missing",lfs))
assert(lfs.link(path,path..".link",true))
assert(not pcall(M.new,path..".link",lfs))
assert(os.remove(path..".link"))
-- Replacement of the pathname cannot be mistaken for the same lock.
assert(a.acquire());assert(os.rename(path,path..".old"))
local f=assert(io.open(path,"wb"));assert(f:write("replacement"));assert(f:close())
assert(not a.held());a.release();assert(not pcall(a.acquire))
assert(os.remove(path));assert(os.rename(path..".old",path))
print("OK: native lock: contention, release, error cleanup, missing/symlink rejection, inode replacement")

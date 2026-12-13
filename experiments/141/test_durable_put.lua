local M=dofile("experiments/141/durable_put.lua")
local lfs=require("lfs")
local root=assert(arg[1]);assert(root:match("^/tmp/ksd%-durable%."))
local path=root.."/sentinel"
local function raw(p,b)local f=assert(io.open(p,"wb"));assert(f:write(b));assert(f:close())end
local function read(p)local f=assert(io.open(p,"rb"));local b=f:read("*a");assert(f:close());return b end
local held=true
local function lock()return held end
assert(M.put(path,"first",lfs,lock) and read(path)=="first")
assert(M.put(path,string.rep("x",1048576),lfs,lock) and #read(path)==1048576)
assert(M.put(path,"old",lfs,lock) and read(path)=="old")
held=false;assert(not pcall(M.put,path,"new",lfs,lock));held=true
assert(read(path)=="old")
for _,b in ipairs({"",string.rep("x",1048577)})do assert(not pcall(M.put,path,b,lfs,lock));assert(read(path)=="old")end
raw(path..".ksd-141-tmp","previous interrupted")
assert(not pcall(M.put,path,"new",lfs,lock))
assert(read(path)=="old" and read(path..".ksd-141-tmp")=="previous interrupted")
assert(os.remove(path..".ksd-141-tmp"))
assert(lfs.link(path,path..".ksd-141-tmp",true))
assert(not pcall(M.put,path,"new",lfs,lock))
assert(read(path)=="old");assert(os.remove(path..".ksd-141-tmp"))
local link=root.."/link"
assert(lfs.link(path,link,true))
assert(not pcall(M.put,link,"new",lfs,lock) and read(path)=="old")
assert(os.remove(link))
assert(lfs.link(root,root.."/alias",true))
assert(not pcall(M.put,root.."/alias/sentinel","new",lfs,lock) and read(path)=="old")
assert(os.remove(root.."/alias"))
-- Loss of the lock after the temp is opened must stop before rename.
local checks=0
local function lost()checks=checks+1;return checks<4 end
assert(not pcall(M.put,path,"new",lfs,lost))
assert(read(path)=="old" and lfs.attributes(path..".ksd-141-tmp","mode")=="file")
assert(os.remove(path..".ksd-141-tmp"))
assert(M.put(path,"new",lfs,lock) and read(path)=="new")
assert(lfs.symlinkattributes(path..".ksd-141-tmp")==nil)
print("OK: native durable put: real fsync/renameat, bounded bytes, unsafe paths, stale temporary and lock loss rejected")

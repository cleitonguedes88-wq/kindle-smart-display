-- Real procfs test: called by Python while another LuaJIT is alive.
local M=dofile("experiments/141/process_census.lua")
local lfs=require("lfs")
local expected=assert(arg[1])
local r=M.census(M.linux(lfs))
local found=false
for _,id in ipairs(r.conflicts)do if id==expected then found=true end end
assert(found and r.status=="conflict" and r.exclusiveProven==false,"concurrent LuaJIT not detected")
print("OK: real procfs detects separate live LuaJIT process; no exclusive authorization")

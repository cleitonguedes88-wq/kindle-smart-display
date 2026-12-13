-- Linux host test of real files, NOT a physical Kindle test.
local lfs=require("lfs")
local M=dofile("experiments/141/file_ports.lua")
local root=assert(arg[1]);assert(root:match("^/tmp/ksd%-ports%."))
local state=root.."/state"
for _,dir in ipairs({root.."/plugins",root.."/plugins/digitalclock.koplugin",root.."/plugins/ksd_ota_validacao.koplugin",state})do assert(lfs.mkdir(dir))end
local service=root.."/plugins/ksd_ota_validacao.koplugin/service.lua"
local display=root.."/plugins/digitalclock.koplugin/main.lua"
local function raw(path,b)
    local f=assert(io.open(path,"wb"));assert(f:write(b));assert(f:close())
end
raw(service,"old");raw(display,"display")
raw(state.."/state.txt","state");raw(state.."/activated.txt","KSD-OTA-ACTIVATED-V1\n")
raw(state.."/backup-main.txt","backup")
local held=true
local writes=0
local ops={
 mode=function(path)return lfs.symlinkattributes(path,"mode")end,
 read=function(path,n)local f=assert(io.open(path,"rb"));local b=f:read(n+1);assert(f:close());assert(b and #b<=n);return b end,
 put=function(path,b)writes=writes+1;raw(path..".ksd-tmp",b);assert(os.rename(path..".ksd-tmp",path))end,
 hash=function(b)return ({old="4eab746cf8040714864674cca6f6fd0748340e77d3a6c3971c83e8628132a993",new="46bc0257c1ad160b9659d85a9d9e8fc1721a074ac7915639612b2e2678ad3507"})[b]or"bad"end,
 decodeState=function(b)assert(b=="state");return {highest=14}end,
}
local p=M.new(root,state,ops,function()return held end)
assert(p.readState().highest==14 and p.read("display")=="display" and not p.intentExists())
local function reject(f)
    local before=writes;assert(not pcall(f));assert(writes==before)
end
reject(function()M.new(root.."/../x",state,ops,function()return true end)end)
reject(function()p.read("../state")end)
for _,n in ipairs({"display","state","marker","backup","alternate","manifest","signature","baseline","intent"})do reject(function()p.put(n,"x")end)end
held=false;reject(function()p.writeIntent("intent")end);held=true
reject(function()p.writeIntent(string.rep("x",513))end)
reject(function()p.put("previous","bad")end)
reject(function()p.put("service","new")end)
assert(lfs.link(display,state.."/transition-141.intent",true))
reject(function()p.writeIntent("intent")end)
assert(os.remove(state.."/transition-141.intent") and p.read("display")=="display")
assert(lfs.link(display,state.."/transition-141.intent.ksd-tmp",true))
reject(function()p.writeIntent("intent")end)
assert(os.remove(state.."/transition-141.intent.ksd-tmp"))
p.writeIntent("intent")
reject(function()p.writeIntent("changed")end)
p.put("previous","old")
reject(function()p.put("previous","old")end)
raw(state.."/backup-main-alt.txt","present");reject(function()p.put("service","new")end);assert(os.remove(state.."/backup-main-alt.txt"))
reject(function()p.put("service","bad")end)
p.put("service","new");reject(function()p.put("service","new")end)
assert(writes==3 and p.read("service")=="new" and p.read("previous")=="old" and p.read("backup")=="backup" and p.readState().highest==14)
-- Reject a symlink in the parent chain; do not write through it.
assert(lfs.link(state,root.."/alias",true))
local alias=M.new(root,root.."/alias",ops,function()return true end)
reject(function()alias.read("state")end)
reject(function()alias.writeIntent("intent")end)
print("OK: file ports: only three writes, protected paths, symlink and parent rejection, no state changes")

-- Real host filesystem and native flock/fsync/renameat, synthetic signed fixture.
-- No production private key, no execution of the display or service chunks.
local lfs=require("lfs")
local M=dofile("experiments/141/integrated_adapter.lua")
local O=dofile("experiments/141/transition_orchestrator.lua")
local root=assert(arg[1]);assert(root:match("^/tmp/ksd%-integrated%."))
local state=root.."/settings/ksd-ota-release-v1"
local sd=root.."/plugins/ksd_ota_validacao.koplugin"
local dd=root.."/plugins/digitalclock.koplugin"
for _,path in ipairs({root.."/settings",state,root.."/plugins",sd,dd})do assert(lfs.mkdir(path))end
local function raw(p,b)local f=assert(io.open(p,"wb"));assert(f:write(b));assert(f:close())end
local function read(p)local f=assert(io.open(p,"rb"));local b=f:read("*a");assert(f:close());return b end
local old="return {} -- original"
local new="return {} -- candidate"
local display="local service=[=["..new.."]=]; return service"
local active=string.rep("a",64)
local baseline="base-v11"
local backup="display-v140"
local rawState="KSD-STATE-V1\nhighest=14\nactive="..active.."\nbackup="..O.BASE.."\npending=-\n"
local expiry=1799712000
local manifest="KSD-OTA-RELEASE-V1\nproject=kindle-smart-display\nchannel=stable\nsequence=14\nversion=1.4.1\nexpires="..expiry.."\nsize="..#display.."\nsha256="..active.."\nbase_sha256="..O.BASE.."\npayload=ksd-main.lua\n"
local sig=string.rep("s",384)
local map={
    abc="ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
    [old]=O.OLD,[new]=O.NEW,[display]=active,[backup]=O.BASE,
    [baseline]="ec054a70f26dac9fb1e6ef7e86607c5de4f612f85dc69cd0ebf6701f80cb5287",
    [manifest]=string.rep("b",64),[sig]=string.rep("c",64),
}
local function crypto(m,s,b)
    if m then return m==manifest and s==sig and 1 or 0 end
    return assert(map[b],"unexpected fixture hash")
end
raw(sd.."/service.lua",old);raw(sd.."/baseline.txt",baseline)
raw(dd.."/main.lua",display);raw(state.."/state.txt",rawState)
raw(state.."/activated.txt","KSD-OTA-ACTIVATED-V1\n")
raw(state.."/manifest.txt",manifest);raw(state.."/manifest.sig",sig)
raw(state.."/backup-main.txt",backup);raw(state.."/transition-141.lock","persistent")
local boot="aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"
local clock=expiry-1
local settings={ksd_ota_validacao=true}
local loader={enabled_plugins={},disabled_plugins={{name="ksd_ota_validacao",path="plugins/ksd_ota_validacao.koplugin"}},loaded_plugins={}}
local cache=nil
local exclusive=false
local storage={getSettingsDir=function()return root.."/settings"end,getFullDataDir=function()return root end}
local ctx={clock=function()return clock end,readBootId=function()return boot end,disabledSettings=function()return settings end,loaderState=function()return loader end,cachedService=function()return cache end,singleInstance=function()return exclusive end}
local a=M.hostTest(root,storage,lfs,crypto,ctx)
assert(a.put==nil and a.writeIntent==nil)
local function absent(p)assert(lfs.symlinkattributes(p)==nil)end
local function preserved()
    assert(read(state.."/state.txt")==rawState and read(state.."/backup-main.txt")==backup and read(dd.."/main.lua")==display and read(sd.."/baseline.txt")==baseline and read(state.."/transition-141.lock")=="persistent" and read(state.."/manifest.txt")==manifest and read(state.."/manifest.sig")==sig)
end
local lock=dofile("experiments/141/native_lock.lua").new(state.."/transition-141.lock",lfs)
assert(lock.acquire());assert(not pcall(a.prepare,new,true));lock.release()
absent(state.."/transition-141.intent")
assert(not pcall(a.prepare,new,false))
raw(state.."/transition-141.intent.ksd-tmp","legacy residue")
assert(not pcall(a.prepare,new,true))
assert(read(state.."/transition-141.intent.ksd-tmp")=="legacy residue")
assert(os.remove(state.."/transition-141.intent.ksd-tmp"))
assert(a.prepare(new,true)=="reboot_required")
local intent=read(state.."/transition-141.intent")
assert(a.prepare(new,true)=="prepared" and read(state.."/transition-141.intent")==intent)
assert(not pcall(a.commit,new,true))
boot="bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"
assert(not pcall(a.commit,new,true)) -- no independent instance proof
exclusive=true;cache={}
assert(not pcall(a.commit,new,true));cache=nil
clock=expiry
assert(not pcall(a.commit,new,true));clock=expiry-1
absent(state.."/service-before-141.lua")
assert(read(sd.."/service.lua")==old);preserved()
raw(sd.."/service.lua.ksd-141-tmp","interrupted")
assert(not pcall(a.commit,new,true))
assert(read(state.."/service-before-141.lua")==old and read(sd.."/service.lua")==old and read(sd.."/service.lua.ksd-141-tmp")=="interrupted")
preserved()
-- Only the test harness may remove the known synthetic scratch residue.
assert(os.remove(sd.."/service.lua.ksd-141-tmp"))
assert(a.commit(new,true)=="restart_required")
assert(read(sd.."/service.lua")==new and read(state.."/service-before-141.lua")==old)
assert(a.commit(new,true)=="already_restart_required")
clock=expiry+1
local r=a.reviewCompletion(new)
assert(r.status=="manual_reenable_review" and r.manifestTime=="expired" and r.writeAuthorized==false)
assert(not pcall(a.commit,new,true))
assert(read(state.."/transition-141.intent")==intent)
preserved()
print("OK: integrated migration: real flock/fsync/renameat, synthetic authorization/reboot, retry after residue, state and backups unchanged")

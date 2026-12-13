-- Experimental reboot barrier. No automatic transition or device writes.
-- A port may write only the separate intent; never OTA state or settings.
local M={}
local NAME="ksd_ota_validacao"
local MAGIC="KSD-TRANSITION-BOOT-V1"
local function digest(s)
    return type(s)=="string" and #s==64 and not s:find("[^0-9a-f]")
end
local function boot(s)
    return type(s)=="string" and #s==36 and
        s:match("^[0-9a-f]+%-[0-9a-f]+%-[0-9a-f]+%-[0-9a-f]+%-[0-9a-f]+$") and
        s:sub(9,9)=="-" and s:sub(14,14)=="-" and s:sub(19,19)=="-" and s:sub(24,24)=="-" and
        not s:find("[^0-9a-f]",25) and s:find("[0-9a-f]") and s~="00000000-0000-0000-0000-000000000000"
end
function M.readLinuxBootId()
    local f=assert(io.open("/proc/sys/kernel/random/boot_id","rb"),"boot identity unavailable")
    local raw=f:read(38);f:close()
    assert(type(raw)=="string" and #raw==37 and raw:sub(-1)=="\n","boot identity invalid")
    local id=raw:sub(1,-2);assert(boot(id),"boot identity invalid")
    return id
end
-- Actual loader shape observed in KOReader v2026.07.1. Do not invoke
-- loadPlugins() here: that would load code while checking its absence.
function M.loaderInactive(settings,loader,cache)
    if type(settings)~="table" or settings[NAME]~=true or type(loader)~="table" or
       type(loader.enabled_plugins)~="table" or type(loader.disabled_plugins)~="table" or
       type(loader.loaded_plugins)~="table" or loader.loaded_plugins[NAME]~=nil or cache~=nil then return false end
    local count=0
    for _,v in pairs(loader.enabled_plugins) do
        if type(v)~="table" or v.name==NAME then return false end
    end
    for _,v in pairs(loader.disabled_plugins) do
        if type(v)~="table" then return false end
        if v.name==NAME then
            if type(v.path)~="string" then return false end
            local path=v.path:gsub("/+","/"):gsub("^%./","")
            if path~="plugins/"..NAME..".koplugin" and path~="/mnt/us/koreader/plugins/"..NAME..".koplugin" then return false end
            count=count+1
        end
    end
    return count==1
end
local function binding(p)
    -- Must be recomputed from authenticated signed bytes and verified local
    -- state; never from an untrusted UI string or a cached digest.
    local b=p.authenticatedBinding()
    assert(type(b)=="table" and b.highest==14 and b.pending=="-" and digest(b.active) and digest(b.manifest) and digest(b.signature) and digest(b.service),"invalid transition binding")
    return b
end
local function encode(id,b)
    assert(boot(id),"invalid boot identity")
    return table.concat({MAGIC,id,"14",b.active,b.manifest,b.signature,b.service,""},"\n")
end
local function decode(raw)
    assert(type(raw)=="string" and #raw<=512,"invalid intent")
    local id,a,m,s,h=raw:match("^"..MAGIC:gsub("%-","%%-").."\n([0-9a-f%-]+)\n14\n([0-9a-f]+)\n([0-9a-f]+)\n([0-9a-f]+)\n([0-9a-f]+)\n$")
    assert(boot(id) and digest(a) and digest(m) and digest(s) and digest(h),"invalid intent")
    return id,{highest=14,pending="-",active=a,manifest=m,signature=s,service=h}
end
function M.prepare(p,confirmed)
    assert(confirmed==true,"confirmation required")
    return p.withGateLock(function()
        local id=p.readBootId()
        local b=binding(p)
        if p.intentExists() then
            local old,prior=decode(p.readIntent())
            assert(encode(old,b)==encode(old,prior),"intent binding changed")
            return "prepared" -- never replace the original boot identity
        end
        local raw=encode(id,b)
        p.writeIntent(raw)
        assert(p.readIntent()==raw,"intent readback failed")
        assert(encode(id,binding(p))==raw,"binding changed during preparation")
        return "reboot_required"
    end)
end
function M.inspectBinding(p)
    local id,expected=decode(p.readIntent())
    local current=p.readBootId()
    assert(boot(current),"invalid current boot identity")
    local b=binding(p)
    assert(encode(id,b)==encode(id,expected),"transition binding changed")
    return current~=id
end
function M.assertBinding(p)
    assert(M.inspectBinding(p)==true,"full device reboot required")
    return true
end
function M.assertReady(p)
    assert(M.assertBinding(p)==true,"binding rejected")
    assert(M.loaderInactive(p.disabledSettings(),p.loaderState(),p.cachedService()),"legacy loader active or unproven")
    -- Independent current-instance exclusion remains an adapter requirement.
    assert(p.singleInstance()==true,"exclusive process not proven")
    return true
end
return M

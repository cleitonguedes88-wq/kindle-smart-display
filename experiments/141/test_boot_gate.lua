local M=dofile("experiments/141/boot_gate.lua")
local OLD="aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"
local NEW="bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"
local function fixture()
    local d={boot=OLD,binding={highest=14,pending="-",active=string.rep("a",64),manifest=string.rep("b",64),signature=string.rep("c",64),service=string.rep("d",64)},intent=nil,writes=0,settings={ksd_ota_validacao=true},loader={enabled_plugins={},disabled_plugins={{name="ksd_ota_validacao",path="plugins/ksd_ota_validacao.koplugin"}},loaded_plugins={}},exclusive=true}
    local p={
        readBootId=function()return d.boot end,
        authenticatedBinding=function()return d.binding end,
        withGateLock=function(f)return f()end,
        intentExists=function()return d.intent~=nil end,
        readIntent=function()return d.intent end,
        writeIntent=function(x)d.writes=d.writes+1;d.intent=x end,
        disabledSettings=function()return d.settings end,
        loaderState=function()return d.loader end,
        cachedService=function()return d.cache end,
        singleInstance=function()return d.exclusive end,
    }
    return p,d
end
local p,d=fixture()
assert(not pcall(M.prepare,p,false) and d.writes==0)
assert(M.prepare(p,true)=="reboot_required" and d.writes==1)
assert(not pcall(M.assertReady,p))
assert(M.prepare(p,true)=="prepared" and d.writes==1)
d.boot=NEW;assert(M.assertReady(p))
assert(M.prepare(p,true)=="prepared" and d.writes==1 and M.assertReady(p))
local cases={
    function(d)d.boot=OLD end,
    function(d)d.boot=nil end,
    function(d)d.boot="00000000-0000-0000-0000-000000000000" end,
    function(d)d.boot="aaaaaaaaaaaa-aaa-aaaa-aaaa-aaaa-aaaa" end,
    function(d)d.intent=nil end,
    function(d)d.intent=d.intent.."extra" end,
    function(d)d.binding.highest=15 end,
    function(d)d.binding.pending="x" end,
    function(d)d.binding.active=string.rep("f",64) end,
    function(d)d.binding.manifest=string.rep("f",64) end,
    function(d)d.binding.signature=string.rep("f",64) end,
    function(d)d.binding.service=string.rep("f",64) end,
    function(d)d.settings.ksd_ota_validacao=nil end,
    function(d)d.loader.enabled_plugins={{name="ksd_ota_validacao"}} end,
    function(d)d.loader.loaded_plugins.ksd_ota_validacao={} end,
    function(d)d.loader.disabled_plugins={} end,
    function(d)d.loader.disabled_plugins[2]=d.loader.disabled_plugins[1] end,
    function(d)d.loader.disabled_plugins[1].path="/unexpected/ksd_ota_validacao.koplugin" end,
    function(d)d.loader.loaded_plugins=nil end,
    function(d)d.cache={} end,
    function(d)d.exclusive=false end,
}
for i,mutate in ipairs(cases) do
    local p,d=fixture();M.prepare(p,true);d.boot=NEW;mutate(d)
    assert(not pcall(M.assertReady,p),"accepted case "..i)
    assert(d.writes==1)
end
-- Crash immediately before or after the intent write; retry preserves boot ID.
for after=0,1 do
    local p,d=fixture();local put=p.writeIntent
    p.writeIntent=function(x)if after==1 then put(x)end;error("cut")end
    assert(not pcall(M.prepare,p,true))
    p.writeIntent=put;M.prepare(p,true);assert(d.writes==1)
    assert(not pcall(M.assertReady,p));d.boot=NEW;assert(M.assertReady(p))
end
p,d=fixture();local put=p.writeIntent
p.writeIntent=function(x)put(x);d.binding.active=string.rep("e",64)end
assert(not pcall(M.prepare,p,true));d.boot=NEW
assert(not pcall(M.assertReady,p))
assert(not pcall(M.prepare,p,true) and d.writes==1)
-- On Linux host confirm real read-only boot-id helper; not evidence for Kindle.
local id=M.readLinuxBootId();assert(type(id)=="string" and #id==36)
print("OK: reboot barrier: 21 rejections, 2 intent cuts, changed binding, repeated preparation, real Linux boot ID")

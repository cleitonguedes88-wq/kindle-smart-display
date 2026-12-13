-- Execute the exact inserted callback body with fake KOReader services.
local function read(p)local f=assert(io.open(p,"rb"));local s=f:read("*a");f:close();return s end
local snippet=read("experiments/141/display_guard/guarded_button.lua.txt")
local function fixture()
    local d={closed=0,called=0,messages=0,scheduled=nil,settings={},external=false}
    local service={check=function()d.called=d.called+1 end}
    local v={name="ksd_ota_validacao",path="plugins/ksd_ota_validacao.koplugin"}
    d.cache={ksd_ota_service_v1=service,pluginloader={enabled_plugins={v},disabled_plugins={},loaded_plugins={ksd_ota_validacao=v}}}
    local env={
        G_reader_settings={readSetting=function()return d.settings end,isTrue=function()return d.external end},
        package={loaded=d.cache},
        UIManager={show=function()d.messages=d.messages+1 end,scheduleIn=function(_,delay,cb)assert(delay==1);d.scheduled=cb end},
        InfoMessage={new=function(_,x)return x end},
        self={onTapClose=function()d.closed=d.closed+1 end},
        dofile=function()error("direct load forbidden")end,
        require=function()error("module load forbidden")end,
    }
    setmetatable(env,{__index=_G})
    local f=assert(loadstring("return function()\n"..snippet.."\nend"))
    setfenv(f,env);return f(),d
end
local f,d=fixture();assert(f()==true and d.closed==1 and d.called==0 and d.scheduled)
d.scheduled();assert(d.called==1 and d.messages==0)
local changes={
 function(d)d.settings.ksd_ota_validacao=true end,
 function(d)d.settings=false end,
 function(d)d.external=true end,
 function(d)d.cache.pluginloader=nil end,
 function(d)d.cache.pluginloader.enabled_plugins={}end,
 function(d)d.cache.pluginloader.disabled_plugins={{name="ksd_ota_validacao"}}end,
 function(d)d.cache.pluginloader.loaded_plugins={}end,
 function(d)d.cache.pluginloader.enabled_plugins[1].path="/unexpected"end,
 function(d)d.cache.pluginloader.enabled_plugins[2]=d.cache.pluginloader.enabled_plugins[1]end,
 function(d)d.cache.ksd_ota_service_v1=nil end,
 function(d)d.cache.ksd_ota_service_v1={}end,
}
for i,mutate in ipairs(changes)do
    local f,d=fixture();mutate(d);assert(f()==true,"case "..i)
    assert(d.messages==1 and d.closed==0 and not d.scheduled and d.called==0)
    local f,d=fixture();assert(f()==true);mutate(d);d.scheduled()
    assert(d.messages==1 and d.called==0,"deferred case "..i)
end
for _,mutate in ipairs({
    function(d)d.cache.ksd_ota_service_v1={check=function()error("wrong service")end}end,
    function(d)d.cache.ksd_ota_service_v1.check=function()error("changed callback")end end,
})do
    local f,d=fixture();f();mutate(d);d.scheduled()
    assert(d.messages==1 and d.called==0)
end
local path=assert(arg[1])
local chunk,err=loadfile(path);assert(chunk,err)
print("OK: actual display button preview: 11 initial and 13 deferred rejections, syntax of complete display, no direct service load")

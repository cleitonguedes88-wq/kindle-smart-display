local path="experiments/141/bundle/preview_action.lua"
local f=assert(io.open(path,"rb"));local src=f:read("*a");f:close()
local function fixture()
    local d={stage="prepare_required",prepared=0,shown={},loads=0}
    local a={
        progress=function()if d.bad then error("bad")end;return {stage=d.stage,writeAuthorized=false}end,
        prepare=function(b,c)assert(b=="candidate" and c==true);d.prepared=d.prepared+1;return "reboot_required"end,
        commit=function()error("UI must never commit")end,
    }
    local env=setmetatable({
        ksd141EmbeddedCore=function()
            return {kindle=function(storage,lfs,crypto,ctx)assert(ctx.singleInstance()==false);return a end},"candidate",function()end
        end,
        require=function(n)d.loads=d.loads+1;if n=="ui/widget/confirmbox" then return {new=function(_,v)return v end}end;assert(n=="datastorage" or n=="libs/libkoreader-lfs");return {}end,
    },{__index=_G})
    local chunk=assert(loadstring(src.."\nreturn ksd141PreviewAction"));setfenv(chunk,env)
    local action=chunk()
    local ui={show=function(_,v)d.shown[#d.shown+1]=v end}
    local info={new=function(_,v)return v end}
    local settings={}
    return function()action(ui,info,settings)end,d
end
for _,stage in ipairs({"disable_legacy","reboot_required","migration_blocked","expired","completion_review","interrupted_write","unknown"})do
    local run,d=fixture();d.stage=stage;run()
    assert(#d.shown==1 and d.shown[1].ok_callback==nil and d.prepared==0)
end
local run,d=fixture();run();local c=d.shown[1];c.cancel_callback();c.ok_callback();assert(d.prepared==0)
run,d=fixture();run();c=d.shown[1];d.stage="migration_blocked";c.ok_callback();assert(d.prepared==0)
run,d=fixture();run();c=d.shown[1];c.ok_callback();c.ok_callback();assert(d.prepared==1)
run,d=fixture();d.bad=true;run();assert(d.prepared==0 and #d.shown==1)
print("OK: migration UI: stage messages, explicit confirmation, stale callback/cancel rejected, no commit")

local M=dofile("experiments/141/transition_orchestrator.lua")
local A,B,C=string.rep("a",64),string.rep("b",64),string.rep("c",64)
local OLD="aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"
local NEW="bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"
local function fixture()
    local d={boot=OLD,st={highest=14,active=A,backup=M.BASE,pending="-"},files={display="authenticated display new-service",manifest="manifest",signature=string.rep("s",384),service="old-service",backup="v140"},writes={},held=false,exclusive=true,settings={ksd_ota_validacao=true},loader={enabled_plugins={},disabled_plugins={{name="ksd_ota_validacao",path="plugins/ksd_ota_validacao.koplugin"}},loaded_plugins={}}}
    local p={}
    function p.withLock(f)
        assert(not d.held,"nested lock");d.held=true
        local ok,r=pcall(f);d.held=false;if not ok then error(r,0)end;return r
    end
    function p.lockHeld()return d.held end
    function p.hash(v)return ({["new-service"]=M.NEW,["old-service"]=M.OLD,["v140"]=M.BASE,["authenticated display new-service"]=A,manifest=B,[string.rep("s",384)]=C})[v] or "bad" end
    function p.checkSyntax()return true end
    function p.read(n)return assert(d.files[n],"missing "..n)end
    function p.exists(n)return d.files[n]~=nil end
    function p.put(n,v)assert(d.held and (n=="previous" or n=="service"));d.writes[#d.writes+1]=n;d.files[n]=v end
    function p.readState()return d.st end
    function p.authenticate(m,s,b)assert(m=="manifest" and s==string.rep("s",384) and b.highest==13 and b.active==M.BASE);return {seq=14,version="1.4.1",base=M.BASE,sha=A,size=#d.files.display}end
    function p.verifyPayload(x,m)assert(#x==m.size and p.hash(x)==m.sha)end
    function p.baselineOK()return true end
    function p.readBootId()return d.boot end
    function p.intentExists()return d.intent~=nil end
    function p.readIntent()return d.intent end
    function p.writeIntent(v)assert(d.held);d.intent=v;d.writes[#d.writes+1]="intent" end
    function p.disabledSettings()return d.settings end
    function p.loaderState()return d.loader end
    function p.cachedService()return d.cache end
    function p.singleInstance()return d.exclusive end
    return p,d
end
local function ready()
    local p,d=fixture()
    assert(M.prepare(p,"new-service",true)=="reboot_required")
    d.boot=NEW;return p,d
end
local p,d=fixture()
assert(not pcall(M.prepare,p,"new-service",false))
assert(#d.writes==0)
assert(M.prepare(p,"new-service",true)=="reboot_required")
assert(M.prepare(p,"new-service",true)=="prepared")
assert(not pcall(M.commit,p,"new-service",true))
assert(#d.writes==1)
d.boot=NEW
assert(M.commit(p,"new-service",true)=="restart_required")
assert(table.concat(d.writes,",")=="intent,previous,service" and d.st.highest==14 and d.files.backup=="v140")
assert(M.commit(p,"new-service",true)=="already_restart_required" and #d.writes==3)
assert(not pcall(M.prepare,p,"new-service",true))
local cases={
 function(p,d)d.boot=OLD end,
 function(p,d)d.cache={}end,
 function(p,d)d.settings.ksd_ota_validacao=false end,
 function(p,d)d.loader.enabled_plugins={{name="ksd_ota_validacao"}}end,
 function(p,d)d.exclusive=false end,
 function(p,d)d.st.highest=15 end,
 function(p,d)d.st.pending="pending" end,
 function(p,d)d.files.backup="bad" end,
 function(p,d)d.files.alternate="bad" end,
 function(p,d)d.files.manifest="bad" end,
 function(p,d)d.files.signature=string.rep("x",384)end,
 function(p,d)d.files.display="bad" end,
 function(p,d)p.verifyPayload=function()return false end end,
 function(p,d)p.verifyPayload=function()error("invalid")end end,
 function(p,d)p.lockHeld=function()return false end end,
 function(p,d)d.files.previous="bad" end,
}
for i,mutate in ipairs(cases)do
 local p,d=ready();mutate(p,d)
 assert(not pcall(M.commit,p,"new-service",true),"accepted "..i)
 assert(#d.writes==1 and d.files.service=="old-service" and not d.held)
end
-- Inject failure before/after either write and retry. No sequence writes.
for cut=1,2 do for after=0,1 do
 local p,d=ready();local put=p.put;local n=0
 p.put=function(k,v)n=n+1;if n==cut and after==0 then error("cut")end;put(k,v);if n==cut and after==1 then error("cut")end end
 assert(not pcall(M.commit,p,"new-service",true) and not d.held)
 p.put=put
 local r=M.commit(p,"new-service",true)
 assert(r=="restart_required" or r=="already_restart_required")
 assert(d.files.previous=="old-service" and d.files.service=="new-service" and d.st.highest==14 and d.files.backup=="v140")
end end
for _,mutate in ipairs({
 function(p,d)d.exclusive=false end,
 function(p,d)d.cache={}end,
 function(p,d)d.files.backup="changed" end,
 function(p,d)d.files.manifest="changed" end,
 function(p,d)d.st.pending="pending" end,
})do
 local p,d=ready();local put=p.put
 p.put=function(k,v)put(k,v);mutate(p,d)end
 assert(not pcall(M.commit,p,"new-service",true))
 assert(#d.writes==2 and d.files.service=="old-service")
end
print("OK: combined gate: 16 rejected cases, 4 cuts, 5 lost preconditions, nil-success legacy verifier, idempotent commit")

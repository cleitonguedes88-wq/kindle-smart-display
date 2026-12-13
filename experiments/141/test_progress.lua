local M=dofile("experiments/141/transition_orchestrator.lua")
local A,B,C=string.rep("a",64),string.rep("b",64),string.rep("c",64)
local OLD="aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"
local NEW="bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"
local function fixture()
    local d={boot=OLD,st={highest=14,active=A,backup=M.BASE,pending="-"},files={display="authenticated display new-service",manifest="manifest",signature=string.rep("s",384),service="old-service",backup="v140"},writes={},held=false,exclusive=true,settings={ksd_ota_validacao=true},loader={enabled_plugins={},disabled_plugins={{name="ksd_ota_validacao",path="plugins/ksd_ota_validacao.koplugin"}},loaded_plugins={}},time="valid",historicalCalls=0}
    local p={}
    function p.withLock(f)
        assert(not d.held);d.held=true
        local ok,r=pcall(f);d.held=false;if not ok then error(r,0)end;return r
    end
    function p.lockHeld()return d.held end
    function p.hash(v)return ({["new-service"]=M.NEW,["old-service"]=M.OLD,["v140"]=M.BASE,["authenticated display new-service"]=A,manifest=B,[string.rep("s",384)]=C})[v] or "bad" end
    function p.checkSyntax()return true end
    function p.read(n)return assert(d.files[n],"missing "..n)end
    function p.exists(n)return d.files[n]~=nil end
    function p.put(n,v)assert(d.held);d.writes[#d.writes+1]=n;d.files[n]=v end
    function p.readState()return d.st end
    local function parse(m,s,b)
        assert(m=="manifest" and s==string.rep("s",384) and b.highest==13 and b.active==M.BASE)
        return {seq=14,version="1.4.1",base=M.BASE,sha=A,size=#d.files.display,timeStatus=d.time}
    end
    function p.authenticate(m,s,b)assert(d.time=="valid","expired");return parse(m,s,b)end
    function p.authenticateHistorical(m,s,b)d.historicalCalls=d.historicalCalls+1;return parse(m,s,b)end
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
local function prepared()
    local p,d=fixture()
    assert(M.prepare(p,"new-service",true)=="reboot_required")
    d.boot=NEW;return p,d
end
local function completed()
    local p,d=prepared()
    assert(M.commit(p,"new-service",true)=="restart_required")
    assert(#d.writes==3 and d.historicalCalls==0)
    return p,d
end
local p,d=fixture()
assert(M.progress(p,"new-service").stage=="prepare_required" and #d.writes==0)
p.temporaryStatus=function()return {{name="intent",suffix=".ksd-141-tmp"}}end
local r=M.progress(p,"new-service")
assert(r.stage=="interrupted_write" and r.writeAuthorized==false and #r.residual==1 and #d.writes==0)
p.temporaryStatus=function()return {}end
d.cache={};assert(M.progress(p,"new-service").stage=="disable_legacy")
assert(not pcall(M.prepare,p,"new-service",true) and #d.writes==0)
d.cache=nil;d.time="expired";assert(M.progress(p,"new-service").stage=="expired")
d.time="valid";assert(M.prepare(p,"new-service",true)=="reboot_required")
assert(M.progress(p,"new-service").stage=="reboot_required" and #d.writes==1)
d.boot=NEW;d.exclusive=false
assert(M.progress(p,"new-service").stage=="migration_blocked" and #d.writes==1)
d.cache={};assert(M.progress(p,"new-service").stage=="disable_legacy")
d.cache=nil;d.exclusive=true;assert(M.commit(p,"new-service",true)=="restart_required")
assert(M.progress(p,"new-service").stage=="completion_review" and #d.writes==3)
d.time="expired";assert(M.progress(p,"new-service").stage=="completion_review")
d.intent=nil;assert(not pcall(M.progress,p,"new-service") and #d.writes==3)
print("OK: migration progress: signed snapshot stages, no advisory writes, active legacy preparation denied")

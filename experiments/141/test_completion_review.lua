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
local p,d=prepared()
d.time="expired"
assert(not pcall(M.commit,p,"new-service",true))
assert(not pcall(M.reviewCompletion,p,"new-service"))
assert(#d.writes==1 and d.historicalCalls==0 and d.files.service=="old-service")
p,d=fixture();d.time="expired"
assert(not pcall(M.prepare,p,"new-service",true) and #d.writes==0 and d.historicalCalls==0)
p,d=completed()
for _,time in ipairs({"valid","expired"})do
    d.time=time
    local r=M.reviewCompletion(p,"new-service")
    assert(r.status=="manual_reenable_review" and r.manifestTime==time and r.writeAuthorized==false)
    assert(#d.writes==3 and d.st.highest==14 and d.settings.ksd_ota_validacao==true and not d.held)
end
assert(not pcall(M.commit,p,"new-service",true) and #d.writes==3)
local cases={
 function(p,d)d.time="unknown"end,
 function(p,d)d.time="future"end,
 function(p,d)d.files.signature=string.rep("x",384)end,
 function(p,d)d.files.manifest="other"end,
 function(p,d)d.files.display="other"end,
 function(p,d)d.files.previous="bad"end,
 function(p,d)d.files.previous=nil end,
 function(p,d)d.files.service="old-service"end,
 function(p,d)d.files.alternate="present"end,
 function(p,d)d.files.backup="bad"end,
 function(p,d)d.st.highest=13 end,
 function(p,d)d.st.pending="pending"end,
 function(p,d)d.boot=OLD end,
 function(p,d)d.exclusive=false end,
 function(p,d)d.cache={}end,
 function(p,d)d.settings.ksd_ota_validacao=false end,
 function(p,d)d.intent=nil end,
 function(p,d)p.authenticateHistorical=nil end,
 function(p,d)p.authenticateHistorical=function()error("bad signature")end end,
 function(p,d)p.lockHeld=function()return false end end,
}
for i,mutate in ipairs(cases)do
    local p,d=completed();mutate(p,d)
    assert(not pcall(M.reviewCompletion,p,"new-service"),"accepted "..i)
    assert(#d.writes==3 and not d.held)
end
print("OK: completion review: valid/expired after replacement, expired before replacement blocked, 20 rejections, zero completion writes")

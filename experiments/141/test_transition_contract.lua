local M=dofile("experiments/141/transition_contract.lua")
local function fixture()
    local data={display="signed display with new-service",manifest="signed manifest",signature=string.rep("s",384),service="old-service",backup="v140"}
    local st={highest=14,active="active-hash",backup=M.BASE,pending="-"}
    local count=0
    local p={}
    function p.withExclusive(f) return f() end
    function p.assertExclusive() return true end
    function p.hash(x) return ({["new-service"]=M.NEW,["old-service"]=M.OLD,["v140"]=M.BASE,[data.display]="active-hash"})[x] or "bad" end
    function p.read(n) assert(data[n],"missing "..n);return data[n] end
    function p.exists(n) return data[n]~=nil end
    function p.put(n,v) count=count+1;data[n]=v end
    function p.readState() return st end
    function p.checkSyntax() return true end
    function p.authenticate(msg,sig,base) assert(msg=="signed manifest" and sig==data.signature and base.highest==13 and base.active==M.BASE);return {seq=14,version="1.4.1",base=M.BASE,sha=st.active} end
    function p.verifyPayload(b) return b=="signed display with new-service" end
    function p.baselineOK() return true end
    return p,data,st,function()return count end
end
local function reject(change,confirmed)
    local p,d,s,n=fixture()
    change(p,d,s)
    assert(not pcall(M.transition,p,"new-service",confirmed~=false))
    assert(n()==0 and d.service~="new-service","unexpected write")
end
local p,d,s,n=fixture()
assert(M.transition(p,"new-service",true)=="restart_required" and n()==2 and d.previous=="old-service")
assert(M.transition(p,"new-service",true)=="already" and n()==2 and s.highest==14)
local changes={
 function()end,
 function(p,d,s)s.highest=13 end,
 function(p,d,s)s.highest=15 end,
 function(p,d,s)s.pending="x" end,
 function(p,d,s)s.backup="x" end,
 function(p,d)d.backup="x" end,
 function(p,d)d.alternate="x" end,
 function(p,d)d.previous="x" end,
 function(p,d)d.service="unknown" end,
 function(p,d)d.signature="short" end,
 function(p,d)d.manifest="changed" end,
 function(p,d)d.display="changed" end,
 function(p)p.baselineOK=function()return false end end,
 function(p)p.checkSyntax=function()return false end end,
 function(p)p.assertExclusive=function()return false end end,
 function(p)p.authenticate=function()return {seq=14,version="1.4.2",base=M.BASE,sha="active-hash"} end end,
 function(p)p.authenticate=function()return {seq=14,version="1.4.1",base="wrong",sha="active-hash"} end end
}
for i,c in ipairs(changes) do reject(c,i~=1) end
-- Cut before/after each durable replacement. Re-entry converges without
-- overwriting previous service or changing local sequence.
for cut=1,2 do
 for after=0,1 do
    local p,d,s,n=fixture()
    local put=p.put;local calls=0
    p.put=function(k,v)
        calls=calls+1
        if calls==cut and after==0 then error("cut before") end
        put(k,v)
        if calls==cut and after==1 then error("cut after") end
    end
    assert(not pcall(M.transition,p,"new-service",true))
    p.put=put
    local result=M.transition(p,"new-service",true)
    assert(result=="already" or result=="restart_required")
    assert(d.previous=="old-service" and d.service=="new-service" and s.highest==14)
 end
end
-- A change in state/manifest/slot while staging the old service blocks replacement.
for i,change in ipairs({
 function(p,d,s)s.highest=15 end,
 function(p,d)d.manifest="changed" end,
 function(p,d)d.alternate="appeared" end,
 function(p,d)d.backup="changed" end,
 function(p)p.assertExclusive=function()return false end end
}) do
    local p,d,s,n=fixture();local put=p.put
    p.put=function(k,v)put(k,v);change(p,d,s)end
    assert(not pcall(M.transition,p,"new-service",true))
    assert(n()==1 and d.service=="old-service" and d.previous=="old-service")
end
print("OK: transition 1.4.1: success/retry, 17 rejection cases, 4 cuts, 5 changed snapshots")

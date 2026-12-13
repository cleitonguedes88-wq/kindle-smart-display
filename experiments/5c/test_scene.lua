
local function make()
    local o=setmetatable({online=true,reads=0,sends={},real={},lights={},magic_registry={},magic_scenes={["1"]={}}},{__index=DigitalClock})
    for i=1,3 do local k=tostring(i);o.magic_registry[k]={mac=k};o.real[k]={on=false,r=1};o.lights[i]={name=k};o.magic_scenes["1"][k]={mac=k,on=true,r=2} end
    context=o;return o
end
local function run(o)o:_applyMagicScene(1)end
local function fail(o,n)
    run(o);assert(#o.sends==n and o.scene==0)
    for _,l in ipairs(o.lights) do assert(l.on==nil)end
end
local o=make();run(o);assert(o.scene==1 and #o.sends==6)
o=make();o.failRead=2;fail(o,0)
o=make();o.magic_registry["2"].mac="bad";fail(o,0)
o=make();o.failSend=2;fail(o,2)
o=make();o.failSend=3;fail(o,3)
o=make();o.hook=function(c)if c.reads==4 then c.online=false end end;fail(o,0)
o=make();o.hook=function(c)if c.reads==5 then c.online=false end end;fail(o,1)
o=make();o.hook=function(c)if c.reads==4 then c.magic_registry["1"]={mac="1"} end end;fail(o,0)
o=make();o.hook=function(c)if c.reads==13 then c.online=false end end;fail(o,6)
o=make();for _,s in pairs(o.real)do s.on=true;s.r=2 end;run(o);assert(o.scene==1 and #o.sends==0)
print("OK scene: 10 cases, preflight, partial failures, connection/registry changes, no retries")


local function make(arp)
    local o=setmetatable({route={iface="wlan0",prefix="192.168.1."},arp=arp or {},magic_registry={
        ["1"]={ip="192.168.1.30"},["2"]={ip="192.168.2.40"}},visible=true,online=true,now=100,queries={}},
        {__index=DigitalClock})
    active=o;o:_startMagicTCPScan();return o
end
local function tick(o)local f=o.scheduled;o.scheduled=nil;if f then f()end end
local o=make();tick(o);assert(o.queries[1][1]=="192.168.1.30")
o=make();local stale=o.scheduled;o:_cancelMagicTCPScan();stale();assert(#o.queries==0 and not o.wizard)
o=make();o.hook=function(x)x.online=false end;tick(o);assert(#o.queries==1 and not o.scheduled and not o.wizard)
o=make();o.hook=function(x)x.route={iface="wlan1",prefix="192.168.1."}end;tick(o);assert(not o.scheduled and not o.wizard)
o=make();o.now=220;tick(o);assert(#o.queries==0 and o.message:find("Tempo limite",1,true))
o=make();o.now=99;tick(o);assert(#o.queries==0 and not o.scheduled)
o=make();o.now=219.8;tick(o);assert(o.queries[1][2]<0.21 and not o.scheduled)
o=make({["192.168.1.30"]="001122334455",["192.168.1.1"]="001122334455",["192.168.1.2"]="001122334466",["192.168.1.3"]="001122334477"})
for i=1,4 do tick(o)end
assert(o.wizard and #o.wizard==3 and not o.scheduled)
assert(o.magic_registry["1"].ip=="192.168.1.30" and o.magic_registry["2"].ip=="192.168.2.40")
print("OK scan: 8 cases, priority, cancellation, route/Wi-Fi changes, deadline, unique MACs")

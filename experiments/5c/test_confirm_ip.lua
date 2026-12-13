
local A="001122334455"
local function make()
    local o=setmetatable({route={iface="wlan0",prefix="192.168.1."},
        arp={["192.168.1.15"]=A},magic_registry={["1"]={ip="192.168.1.10",mac=A}},
        lights={{name="Fita 1"}},dimen={w=1024},visible=true,online=true,reads=0,saves=0},
        {__index=DigitalClock})
    active=o;return o
end
local function locate(o)o:_locateMagicIP(1);assert(o.magic_wizard);return o.magic_wizard.buttons[1]end
local function unchanged(o)assert(o.saves==0 and o.magic_registry["1"].ip=="192.168.1.10")end
local o=make();local buttons=locate(o);unchanged(o);buttons[2].callback()
assert(o.saves==1 and o.magic_registry["1"].ip=="192.168.1.15" and o.refreshed)
buttons[2].callback();assert(o.saves==1)
o=make();buttons=locate(o);buttons[1].callback();buttons[2].callback();unchanged(o)
o=make();buttons=locate(o);o.online=false;buttons[2].callback();unchanged(o)
o=make();buttons=locate(o);o.route={iface="wlan1",prefix="192.168.1."};buttons[2].callback();unchanged(o)
o=make();buttons=locate(o);o.arp["192.168.1.15"]="001122334466";buttons[2].callback();unchanged(o)
o=make();buttons=locate(o);o.hook=function(x)x.online=false end;buttons[2].callback();unchanged(o)
o=make();buttons=locate(o);o.hook=function(x)x.route={iface="wlan1",prefix="192.168.1."}end;buttons[2].callback();unchanged(o)
o=make();buttons=locate(o);o.failSave=true;buttons[2].callback()
assert(o.saves==1 and o.magic_registry["1"].ip=="192.168.1.10" and not o.refreshed)
o=make();o.arp={["192.168.1.10"]=A};o:_locateMagicIP(1);unchanged(o);assert(o.refreshed and not o.magic_wizard)
print("OK IP confirmation: 9 cases; stale/repeated callbacks, network changes and failed persistence")

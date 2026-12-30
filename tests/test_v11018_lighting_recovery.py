"""Real read scheduler, MAC/IP recovery and group power on synthetic LANs."""
import re, shutil, subprocess, tempfile
from pathlib import Path
source=(Path(__file__).resolve().parents[1]/"ksd-main.lua").read_text()
def extract(name, local=False):
    prefix="local function " if local else "function DigitalClock:"
    m=re.search(r"^"+re.escape(prefix+name)+r"\([^\n]*\)\n.*?^end[ \t]*$",source,re.M|re.S)
    assert m,name
    return m.group()
parts=[r'''
local DigitalClock,UIManager={},{}
local now,queue,devices,arp,created,writes=0,{},{},{},{},{}
local route={iface="wlan0",prefix="192.168.99."}
local online=true
package.loaded.socket={gettime=function() return now end}
function UIManager:scheduleIn(delay,cb) queue[cb]=now+delay end
function UIManager:unschedule(cb) queue[cb]=nil end
local function magicSubnet() return route end
local function magicARP() return arp end
-- Mock the selected kernel route; the dedicated continuity regression executes
-- the actual route comparison and cancellation paths.
function DigitalClock:_magicRoute() return magicSubnet() end
function DigitalClock:_magicRouteMatches(old)
    local current=magicSubnet()
    return old and current and current.iface==old.iface and current.prefix==old.prefix
end
function DigitalClock:_magicOnline() return online end
function DigitalClock:_cancelMagicScan() end
function DigitalClock:_magicSceneStillMatches() return false end
function DigitalClock:_panelRedraw() end
function DigitalClock:_redrawMagicReadings() end
function DigitalClock:_resetReturnTimer() end
function DigitalClock:_magicSceneNotice(msg) self.notice=msg end
local function closeMagicQuery(j) if j then j.closed=true end end
local function beginMagicQuery(ip,limit,packet,authorize)
    if not ip then return nil,"IPv4 inválido" end
    assert(ip:match("^192%.168%.99%.%d+$"),"outside local network")
    local j={ip=ip,deadline=now+limit,count=0,packet=packet,authorize=authorize}
    created[#created+1]=j;return j
end
local function pollMagicQuery(j)
    assert(not j.closed)
    local d=devices[j.ip]
    j.count=j.count+1
    if j.packet then
        local allowed,reason=j.authorize()
        if not allowed then closeMagicQuery(j);return true,nil,reason end
        assert(d and d.mac==arp[j.ip] and d.model==0x33)
        writes[#writes+1]=d.mac
        d.on=j.packet:byte(2)==0x23
        closeMagicQuery(j);return true,true
    end
    if not d or d.offline then
        if now>=j.deadline then closeMagicQuery(j);return true,nil,"Tempo limite atingido" end
        return false
    end
    if j.count<2 then return false end
    if not d.noarp then arp[j.ip]=d.mac end
    closeMagicQuery(j);return true,{model=d.model,on=d.on,mode=0x61,r=255,g=255,b=255}
end
local function advance()
    local cb,at
    for k,t in pairs(queue) do if not at or t<at then cb,at=k,t end end
    assert(cb,"missing callback")
    queue[cb]=nil;now=at;cb()
end
local function active(d)
    local n=0
    while d.magic_refresh or d.magic_operation do
        advance();n=n+1;assert(n<4000,"scheduler loop")
    end
end
''']
for n in ("privateMagicIP","magicMAC","cleanMagicRegistry"):
    parts.append(extract(n,True))
parts.append("local magicPowerIdentity")
a=source.index("magicPowerIdentity=function(entry)")
b=source.index("-- Match only enrolled MACs",a)
parts.append(source[a:b])
for n in ("magicUniqueIP","magicRecoveredRegistry","magicDisplayKey"):
    parts.append(extract(n,True))
for n in ("_invalidateMagicStates","_cancelMagicRead","_cancelMagicRefresh","_magicVisible",
          "_applyMagicReading","_queueMagicRead","_startMagicRefresh","_refreshMagicAfterInteraction",
          "_startMagicRecovery","_cancelMagicOperation","_magicOperationReady","_startMagicOperation"):
    parts.append(extract(n))
for n in ("cooperativeMagicExchange","cooperativeMagicQuery","sendMagicPower","magicSceneRead"):
    parts.append(extract(n,True))
for n in ("_controlMagicGroupBody","_controlMagicGroup"):
    parts.append(extract(n))
parts.append(r'''
local mac={"020000000001","020000000002","020000000003"}
local ip={"192.168.99.10","192.168.99.11","192.168.99.12"}
local function make()
    now,queue,devices,arp,created,writes=0,{},{},{},{},{}
    route={iface="wlan0",prefix="192.168.99."};online=true
    local registry={}
    for i=1,3 do registry[tostring(i)]={ip=ip[i],mac=mac[i]} end
    local d=setmetatable({panel_open=true,page=2,settings_open=false,scene=0,
        lights={{},{},{}},magic_registry=registry,magic_registry_saved=registry},{__index=DigitalClock})
    return d,registry
end
local function device(address,i,model,on)
    devices[address]={mac=mac[i],model=model or 0x33,on=on or false}
end
local function shut(d)
    d.page=1;d:_cancelMagicRefresh()
    assert(not next(queue))
    for _,j in ipairs(created) do assert(j.closed,"socket leak") end
end
-- Reproduce swapped IPs with the first controller absent. Both recover
-- automatically, persistent registry stays identical, group command succeeds.
local d,original=make()
device(ip[3],2);device(ip[2],3)
d:_startMagicRefresh()
local n=0
while not (d.lights[2].on~=nil and d.lights[3].on~=nil) do
    advance();n=n+1;assert(n<300,"swap not recovered")
end
assert(d.magic_registry["2"].ip==ip[3] and d.magic_registry["3"].ip==ip[2])
assert(d.magic_registry["1"].mac==mac[1] and d.magic_registry_saved==original)
assert(original["2"].ip==ip[2] and original["3"].ip==ip[3] and #writes==0)
d:_controlMagicGroup("on")
while d.magic_operation do advance() end
assert(#writes==2 and devices[ip[3]].on and devices[ip[2]].on)
d:_controlMagicGroup("off")
while d.magic_operation do advance() end
assert(#writes==4 and not devices[ip[3]].on and not devices[ip[2]].on)
shut(d)
print("OK: two-way swapped IPs, offline strip, group on/off, saved MACs unchanged")

-- Offline strip's old address is taken by a present strip. Keep MAC and saved
-- association, mark its runtime address unresolved instead of duplicating IP.
d,original=make()
device(ip[1],2);device(ip[2],3)
d:_startMagicRefresh()
n=0
while not (d.lights[2].on~=nil and d.lights[3].on~=nil) do advance();n=n+1;assert(n<300) end
assert(d.magic_registry["1"].ip==nil and d.magic_registry["1"].mac==mac[1])
assert(d.magic_registry["1"].last_ip==ip[1] and original["1"].ip==ip[1])
assert(d.magic_registry["2"].ip==ip[1] and d.magic_registry["3"].ip==ip[2])
assert(#writes==0)
d:_controlMagicGroup("on")
while d.magic_operation do advance() end
assert(#writes==2 and devices[ip[1]].on and devices[ip[2]].on)
-- The previously offline controller returns at a free address in the high
-- range, absent from ARP. The bounded sweep discovers and restores it.
local new="192.168.99.249"
device(new,1)
d:_startMagicRefresh()
active(d)
assert(d.magic_registry["1"].ip==new and d.lights[1].on==false)
assert(d.magic_registry_saved==original and #writes==2)
shut(d)
print("OK: offline address reclaimed, offline identity retained, scan reaches high IP")

-- An unknown MAC or another model is never adopted. Two observed IPs for
-- one MAC are ambiguous; keep the old association and never send power.
d,original=make()
device(ip[1],1);devices[ip[2]]={mac="020000000009",model=0x33,on=false}
device("192.168.99.20",2,0x99)
device("192.168.99.21",3);device("192.168.99.22",3)
arp["192.168.99.21"]=mac[3];arp["192.168.99.22"]=mac[3]
d:_startMagicRefresh();active(d)
assert(d.magic_registry==original and d.lights[2].on==nil and d.lights[3].on==nil and #writes==0)
shut(d)
print("OK: wrong MAC, model and ambiguous MAC rejected")

-- Cancel discovery during network change, page exit, or a concurrent
-- registration replacement. No partial commit; all sockets closed.
for _,kind in ipairs({"wifi","route","page","registry"}) do
    d,original=make()
    device(ip[1],1);device("192.168.99.222",2)
    d:_startMagicRefresh()
    n=0
    while not d.magic_recovery_scan do advance();n=n+1;assert(n<200) end
    advance()
    assert(d.magic_refresh)
    if kind=="wifi" then online=false
    elseif kind=="route" then route={iface="other",prefix="192.168.88."}
    elseif kind=="page" then d.page=3
    else d.magic_registry={} end
    advance()
    assert(not d.magic_refresh and #writes==0 and d.magic_registry_saved==original)
    if kind~="registry" then assert(d.magic_registry==original) end
    shut(d)
end
print("OK: cancellation, stale registry, changed route; no socket leaks or commands")

-- Direct planner results retain all identities through a three-way exchange.
d,original=make()
local r=assert(magicRecoveredRegistry(original,{["1"]=ip[2],["2"]=ip[3],["3"]=ip[1]}))
for i=1,3 do assert(r[tostring(i)].mac==mac[i]) end
assert(r["1"].ip==ip[2] and r["2"].ip==ip[3] and r["3"].ip==ip[1])
assert(not magicRecoveredRegistry(original,{}))
print("OK: atomic three-way permutation")
''')
runner=shutil.which("luajit") or shutil.which("lua") or shutil.which("texlua")
assert runner
with tempfile.TemporaryDirectory() as td:
    f=Path(td)/"test.lua";f.write_text("\n".join(parts))
    subprocess.run([runner,str(f)],check=True,timeout=20)

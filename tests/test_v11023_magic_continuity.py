"""Actual LED coordinator, scene and group behavior with synthetic local routes.
No live LAN access, physical controllers, writes to settings or user data.
"""
import re, shutil, subprocess, tempfile
from pathlib import Path
src=(Path(__file__).resolve().parents[1]/"ksd-main.lua").read_text()
def fn(name,local=False):
    prefix="local function " if local else "function DigitalClock:"
    m=re.search(r"^"+re.escape(prefix+name)+r"\([^\n]*\)\n.*?^end[ \t]*$",src,re.M|re.S)
    assert m,name
    return m.group()
parts=[r'''
local DigitalClock,UIManager={},{}
local now,queue,devices,arp,created,writes,route,online=0,{},{},{},{},{},nil,true
package.loaded.socket={gettime=function()return now end}
function UIManager:scheduleIn(delay,cb) assert(not queue[cb],"duplicate callback");queue[cb]=now+delay end
function UIManager:unschedule(cb) if cb then queue[cb]=nil end end
local function magicSubnet() return route and {iface=route.iface,prefix=route.prefix} end
local function magicARP(r) return arp end
function DigitalClock:_magicRoute() return magicSubnet() end
function DigitalClock:_magicOnline() return online end
function DigitalClock:_cancelMagicScan() end
function DigitalClock:_panelRedraw() end
function DigitalClock:_redrawMagicReadings() end
function DigitalClock:_resetReturnTimer() end
function DigitalClock:_magicSceneNotice(msg) self.notice=msg end
function DigitalClock:_savePanelSettings(key,value) assert(key=="magic_scenes_v1");self.saved=value;return true end
local function closeMagicQuery(j) if j then j.closed=true end end
local function beginMagicQuery(ip,limit,packet,authorize)
    assert(route and ip:sub(1,#route.prefix)==route.prefix,"query outside selected local network")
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
        assert(d and not d.offline and d.mac==arp[j.ip] and d.model==0x33,"unsafe write")
        writes[#writes+1]=j.ip
        if j.packet:byte(1)==0x71 then d.on=j.packet:byte(2)==0x23
        else assert(j.packet:byte(1)==0x31);d.r,d.g,d.b=j.packet:byte(2,4) end
        closeMagicQuery(j);return true,true
    end
    if not d or d.offline then
        if now>=j.deadline then closeMagicQuery(j);return true,nil,"Tempo limite atingido" end
        return false
    end
    if j.count<2 then return false end
    arp[j.ip]=d.mac
    closeMagicQuery(j);return true,{model=d.model,on=d.on,mode=0x61,r=d.r,g=d.g,b=d.b}
end
local function advance()
    local cb,at
    for k,t in pairs(queue) do if not at or t<at then cb,at=k,t end end
    assert(cb,"no callback");queue[cb]=nil;now=at;cb()
end
local function active(d)
    local n=0
    while d.magic_refresh or d.magic_operation do advance();n=n+1;assert(n<3000,"loop") end
end
''']
for n in ("privateMagicIP","magicMAC","cleanMagicRegistry"):
    parts.append(fn(n,True))
a=src.index("magicPowerIdentity=function(entry)")
b=src.index("-- Match only enrolled MACs",a)
parts.append("local magicPowerIdentity\n"+src[a:b])
for n in ("magicUniqueIP","magicRecoveredRegistry","magicDisplayKey"):
    parts.append(fn(n,True))
for n in ("_invalidateMagicStates","_cancelMagicRead","_cancelMagicRefresh","_magicVisible","_applyMagicReading",
          "_queueMagicRead","_startMagicRefresh","_refreshMagicAfterInteraction","_startMagicRecovery",
          "_cancelMagicOperation","_magicOperationReady","_startMagicOperation"):
    parts.append(fn(n))
# Include actual route comparison if present; the route is a fake kernel snapshot.
if "function DigitalClock:_magicRouteMatches" in src:
    parts.append(fn("_magicRouteMatches"))
for n in ("cooperativeMagicExchange","cooperativeMagicQuery","sendMagicPower","magicBrightnessPacket",
          "sendMagicBrightness","magicBrightnessMatches"):
    parts.append(fn(n,True))
parts.append('local MAGIC_SCENE_NAMES={"Indireta","Leitura","Quente","Descanso"}')
for n in ("sceneByte","cleanMagicScenes","magicSceneRead","magicSceneMatches"):
    parts.append(fn(n,True))
for n in ("_magicSceneStillMatches","_captureMagicSceneBody","_applyMagicSceneBody","_controlMagicGroupBody",
          "_controlMagicGroup","_captureMagicScene","_applyMagicScene"):
    parts.append(fn(n))
parts.append(r'''
local ip={"192.168.99.10","192.168.99.11","192.168.99.12"}
local mac={"020000000001","020000000002","020000000003"}
local function make(missing)
    now,queue,devices,arp,created,writes=0,{},{},{},{},{}
    route={iface="wlan0",prefix="192.168.99."};online=true
    local reg,scene={},{}
    for i=1,3 do
        reg[tostring(i)]={ip=ip[i],mac=mac[i]}
        scene[tostring(i)]={mac=mac[i],on=true,r=90,g=80,b=70}
        devices[ip[i]]={mac=mac[i],model=0x33,on=false,r=90,g=80,b=70,offline=i==missing}
    end
    return setmetatable({panel_open=true,page=2,scene=0,lights={{name="A"},{name="B"},{name="C"}},
        magic_registry=reg,magic_registry_saved=reg,magic_scenes={["1"]=scene}},{__index=DigitalClock}),reg
end
local function stop(d)
    d.page=1;d:_cancelMagicRefresh()
    assert(not next(queue),"timer leaked")
    for _,j in ipairs(created) do assert(j.closed,"socket leaked") end
end
local function waitRecovery(d)
    d:_startMagicRefresh()
    local n=0
    while not d.magic_recovery_scan do advance();n=n+1;assert(n<200) end
    assert(d.magic_refresh and d.lights[1].on==false and d.lights[2].on==false)
end
-- Cancel a group action that preempted read-only discovery. A known loss occurs
-- after one explicit write. Recovery must restore read polling, never repeat writes.
local d,reg=make(3);waitRecovery(d)
d:_controlMagicGroup("on")
while #writes==0 do advance() end
online=false;advance()
assert(not d.magic_operation and d.magic_next_read,"read timer lost after interrupted operation")
assert(#writes==1 and d.scene==0 and d.lights[1].on==nil and d.magic_registry_saved==reg)
online=true;advance();active(d)
assert(#writes==1 and d.lights[1].on==true and d.lights[2].on==false and d.lights[3].on==nil)
stop(d)
print("OK: preempted discovery, disconnect during group, read-only recovery, no resend")
-- Change selected interface while the same prefix and all MACs remain valid.
-- Existing identity checks alone would accept the later writes.
d,reg=make();d:_controlMagicGroup("on")
while #writes==0 do advance() end
route={iface="other",prefix="192.168.99."};advance()
assert(not d.magic_operation and #writes==1 and d.magic_next_read,"group resumed on a changed route")
advance();active(d);assert(#writes==1);stop(d)
-- Changed subnet or missing route never opens connection to the old IPs.
d,reg=make();route={iface="other",prefix="192.168.88."};d:_startMagicRefresh(true,true)
-- Mark recovery already attempted to isolate ordinary queries; full /24 scan
-- also has its own existing regression.
d.magic_recovery_scan={iface="other",prefix="192.168.88.",time=now}
active(d);assert(#created==0 and #writes==0 and d.magic_next_read)
d:_controlMagicGroup("on");active(d);assert(#created==0 and #writes==0)
route=nil;d:_startMagicRefresh();assert(not d.magic_refresh and d.magic_next_read)
stop(d)
print("OK: route is pinned, old subnet not contacted, missing route handled")
-- Recovery abort invalidates previously credible readings, not just scan data.
d,reg=make(3);waitRecovery(d);advance()
route={iface="other",prefix="192.168.99."};advance()
assert(not d.magic_refresh and d.magic_next_read and d.lights[1].on==nil and d.lights[2].on==nil)
assert(d.magic_registry==reg and d.magic_registry_saved==reg and #writes==0);stop(d)
-- Cancel a normal read in flight on route change, close sockets and clear highlights.
d,reg=make();d:_startMagicRefresh();advance()
route={iface="other",prefix="192.168.99."};advance()
assert(not d.magic_refresh and d.magic_next_read and d.lights[1].on==nil)
assert(#writes==0);stop(d)
print("OK: route change cancels normal reads and discovery, clears stale states")
-- A scene stays all-or-nothing at preflight; a missing strip never causes
-- an automatic partial scene or overwrites the previous captured scene.
d,reg=make(3);local old=d.magic_scenes
d:_applyMagicScene(1);active(d);assert(#writes==0 and d.scene==0 and d.magic_scenes==old and not d.saved)
-- Skip any running discovery only to exercise the owner's next explicit action.
d:_cancelMagicRead();d:_captureMagicScene(1);active(d)
assert(#writes==0 and d.magic_scenes==old and not d.saved)
d:_cancelMagicRead();devices[ip[3]].offline=false
d:_applyMagicScene(1);active(d)
assert(#writes==3 and d.scene==1 and d.magic_scenes==old)
for i=1,3 do assert(devices[ip[i]].on) end
stop(d)
print("OK: scene preflight blocks unavailable device, capture preserved, full scene applies")
d,reg=make();old=d.magic_scenes;d:_applyMagicScene(1)
while #writes==0 do advance() end
devices[ip[2]].offline=true;active(d)
assert(#writes==1 and d.scene==0 and d.magic_scenes==old and not d.saved)
stop(d)
d,reg=make();d:_startMagicOperation(function() error("simulated coroutine failure") end)
advance();assert(not d.magic_operation and d.magic_next_read and #writes==0)
advance();active(d);assert(#writes==0 and d.lights[1].on==false);stop(d)
print("OK: interrupted scene is not replayed, unexpected operation failure restores read polling")
-- No timer is recreated on page exit, because navigation owns cancellation.
d,reg=make();d:_controlMagicGroup("on")
while #writes==0 do advance() end
d.page=1;advance();assert(not d.magic_operation and not next(queue) and #writes==1)
stop(d)
print("OK: page-exit cancellation never restarts control or off-page polling")
''')
runner=next(shutil.which(x) for x in ("luajit","texlua","lua") if shutil.which(x))
with tempfile.TemporaryDirectory() as tmp:
    p=Path(tmp)/"lighting.lua";p.write_text("\n".join(parts))
    subprocess.run([runner,str(p)],check=True,timeout=20)

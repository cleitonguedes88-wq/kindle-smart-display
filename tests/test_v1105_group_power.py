"""Use actual group control and scheduler with simulated Magic Home devices."""
import re, shutil, subprocess, tempfile
from pathlib import Path
src=(Path(__file__).resolve().parents[1]/"ksd-main.lua").read_text()
def extract(name, local=False):
    prefix="local function " if local else "function DigitalClock:"
    m=re.search(r"^"+re.escape(prefix+name)+r"\([^\n]*\)\n.*?^end[ \t]*$",src,re.M|re.S)
    assert m, name
    return m.group()
prefix=r'''
local DigitalClock={}
local UIManager={}
local queue,now,devices,writes,reads={},0,{},{},{}
function UIManager:scheduleIn(delay,cb) queue[cb]=now+delay end
function UIManager:unschedule(cb) queue[cb]=nil end
function DigitalClock:_magicVisible() return self.visible end
function DigitalClock:_magicOnline() return self.online end
function DigitalClock:_magicRoute() return {iface="wlan0",prefix="192.168.99."} end
function DigitalClock:_magicRouteMatches(old)
    local current=self:_magicRoute()
    return old and current.iface==old.iface and current.prefix==old.prefix
end
local function ip(i) return "192.168.99."..tostring(10+i) end
function DigitalClock:_queueMagicRead(delay) self.read_scheduled=delay end
function DigitalClock:_resetReturnTimer() end
function DigitalClock:_panelRedraw() end
function DigitalClock:_redrawMagicReadings() end
function DigitalClock:_magicSceneNotice(msg) self.notice=msg end
function DigitalClock:_cancelMagicRead() self.magic_refresh=nil;self.read_cancelled=true end
function DigitalClock:_refreshMagicAfterInteraction() self.refreshed=true end
local function privateMagicIP(ip) return ip end
local function magicMAC(mac) return mac end
local function magicPowerIdentity(entry)
    if devices[entry.ip].badmac then return nil,"MAC não confirmado. Confira IP e recadastre." end
    return true
end
local function closeMagicQuery(j) if j then j.closed=true end end
local function beginMagicQuery(ip,limit,packet,authorize)
    local d=devices[ip]
    assert(d,"unknown device")
    return {ip=ip,packet=packet,authorize=authorize}
end
local function pollMagicQuery(j)
    assert(not j.closed)
    local d=devices[j.ip]
    if j.packet then
        local permitted,err=j.authorize()
        if not permitted then return true,nil,err end
        assert(not d.badmac and not d.offline and not d.model,"unauthorized write")
        writes[#writes+1]={ip=j.ip,on=j.packet:byte(2)==0x23}
        assert(j.packet:byte(2)==0x23 or j.packet:byte(2)==0x24)
        if not d.nochange then d.on=j.packet:byte(2)==0x23 end
        if d.dropafter then d.offline=true end
        if d.senderr then return true,nil,"send error" end;return true,true
    end
    reads[#reads+1]=j.ip
    if d.offline then return true,nil,"Tempo limite atingido" end
    return true,{model=d.model or 0x33,on=d.on,mode=0x61,r=255,g=255,b=255}
end
local function advance()
    local cb,at
    for k,t in pairs(queue) do if not at or t<at then cb,at=k,t end end
    assert(cb,"no callback");queue[cb]=nil;now=at;cb()
end
local function finish()
    local count=0
    while next(queue) do advance();count=count+1;assert(count<300) end
end
'''
parts=[prefix]
for name in ("_invalidateMagicStates","_applyMagicReading","_cancelMagicOperation","_magicOperationReady","_startMagicOperation"):
    parts.append(extract(name))
for name in ("cooperativeMagicExchange","cooperativeMagicQuery","sendMagicPower","magicSceneRead"):
    parts.append(extract(name,True))
for name in ("_controlMagicGroupBody","_controlMagicGroup"):
    parts.append(extract(name))
parts.append(r'''
local function make(on)
    queue,now,devices,writes,reads={},0,{},{},{}
    for i=1,3 do devices[ip(i)]={on=on} end
    return setmetatable({visible=true,online=true,scene=2,lights={{name="Cabeceira"},{name="Mesa"},{name="Parede"}},magic_registry={
        ["1"]={ip=ip(1),mac="A"},["2"]={ip=ip(2),mac="B"},["3"]={ip=ip(3),mac="C"}}},{__index=DigitalClock})
end
local function run(d,action)
    d:_controlMagicGroup(action);finish()
    assert(not d.magic_operation and d.refreshed and not d.notice)
end
local d=make(false)
devices[ip(1)].offline=true
for i=2,3 do d.lights[i].magic_state={};d.lights[i].on=false end
d.magic_refresh=true
run(d,"on")
assert(d.read_cancelled and #writes==2 and writes[1].ip==ip(2) and writes[2].ip==ip(3))
assert(devices[ip(2)].on and devices[ip(3)].on and d.lights[1].on==nil and d.lights[2].on and d.lights[3].on)
assert(d.magic_status:find("2/3 confirmadas",1,true) and d.scene==0)
-- Both directions, even without a cached state.
d=make(true);devices[ip(1)].offline=true;run(d,"off")
assert(#writes==2 and not devices[ip(2)].on and not devices[ip(3)].on)
-- Missing registration or unsafe identity only blocks that endpoint.
d=make(false);d.magic_registry["1"]=nil;run(d,"on");assert(#writes==2)
d=make(false);devices[ip(1)].badmac=true;run(d,"on");assert(#writes==2 and d.lights[1].on==nil)
d=make(false);devices[ip(2)].model=0x99;run(d,"on");assert(#writes==2 and d.lights[2].on==nil)
-- Failed write verification does not prevent the next strip, and never resends.
d=make(false);devices[ip(1)].nochange=true;run(d,"on")
assert(#writes==3 and d.lights[1].on==false and d.lights[2].on and d.lights[3].on)
d=make(false);devices[ip(1)].dropafter=true;run(d,"on")
assert(#writes==3 and d.lights[1].on==nil and d.lights[2].on and d.lights[3].on)
-- If transport is ambiguous but target state is verified, count confirmed state.
d=make(false);devices[ip(1)].senderr=true;run(d,"on")
assert(#writes==3 and d.magic_status=="Todas ligadas · 3/3")
-- Already in target state: no write, but independently verified.
d=make(true);run(d,"on");assert(#writes==0 and d.magic_status=="Todas ligadas · 3/3")
d=make(false);for i=1,3 do devices[ip(i)].offline=true end
run(d,"on");assert(#writes==0 and d.magic_status:find("0/3 confirmadas",1,true))
-- Intentional cancellation is operation-wide, not a device failure.
for _,cancel in ipairs({"wifi","page","registry"}) do
    d=make(false);d:_controlMagicGroup("on")
    while #writes==0 do advance() end
    if cancel=="wifi" then d.online=false elseif cancel=="page" then d.visible=false
    else d.magic_registry["3"]={ip=ip(3),mac="other"} end
    finish();assert(#writes==1 and not d.magic_operation and not d.refreshed)
end
-- Authorization rechecks identity immediately before the actual send.
d=make(false);d:_controlMagicGroup("on");advance();advance()
devices[ip(1)].badmac=true
finish();assert(#writes==2 and writes[1].ip==ip(2) and d.lights[1].on==nil)
-- No duplicate commands queued and no preemption of registration.
d=make(false);d:_controlMagicGroup("on");d:_controlMagicGroup("off");finish()
assert(#writes==3 and devices[ip(1)].on and devices[ip(2)].on and devices[ip(3)].on)
d=make(false);d.magic_wizard=true;d:_controlMagicGroup("on");assert(#writes==0 and d.notice and not d.magic_operation)
d=make(false);d:_controlMagicGroup("toggle");assert(not d.magic_operation)
print("OK: group power regression scenarios")
''')
exe=shutil.which("luajit") or shutil.which("lua") or shutil.which("texlua")
assert exe
with tempfile.TemporaryDirectory() as td:
    p=Path(td)/"test.lua";p.write_text("\n".join(parts))
    subprocess.run([exe,str(p)],check=True)

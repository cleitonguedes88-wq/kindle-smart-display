"""Regression tests for the KSD V1.7.1 cooperative Magic Home read coordinator.

Uses the real Lua functions with deterministic fake sockets, time and UI.
No external networking, controller writes or hardware are required.
"""
import re
import shutil
import subprocess
import tempfile
from pathlib import Path

source = (Path(__file__).resolve().parents[1] / "ksd-main.lua").read_text()

def extract(name, local=False):
    prefix = "local function " if local else "function DigitalClock:"
    match = re.search(r"^" + re.escape(prefix + name) + r"\([^\n]*\)\n.*?^end[ \t]*$", source, re.M | re.S)
    assert match, name
    return match.group(0)

prefix = r'''
local DigitalClock={}
local now,queue,dirty,created=0,{},{},{}
local UIManager={}
function UIManager:scheduleIn(delay,cb) queue[cb]=now+delay end
function UIManager:unschedule(cb) queue[cb]=nil end
function UIManager:setDirty(widget,mode,region)
    dirty[#dirty+1]={mode=mode,region=region}
end
local Geom={new=function(self,t) return t end}
local MAGIC_LAYOUT={device={x=36,y=210,w=447,h=121,step=142}}
local state={on=true,model=0x33,r=255,g=255,b=255,mode=0x61}
local function magicMAC(mac) if mac=="bad" then return nil end return mac end
local function beginMagicQuery(ip,limit)
    local j={ip=ip,deadline=now+limit,count=0}
    created[#created+1]=j;return j
end
local function closeMagicQuery(job) if job then job.closed=true end end
local function pollMagicQuery(job)
    assert(not job.closed)
    job.count=job.count+1
    if job.ip=="192.168.99.10" then
        if now>=job.deadline then closeMagicQuery(job);return true,nil,"Tempo limite atingido" end
        return false
    end
    if job.count<2 then return false end
    closeMagicQuery(job);return true,state
end
local magicPowerIdentity=function(entry)
    return entry.mac~="wrong", "MAC não confirmado. Confira IP e recadastre."
end
local function advance()
    local selected,at
    for cb,t in pairs(queue) do if not at or t<at then selected,at=cb,t end end
    assert(selected,"queue exhausted")
    now=at;queue[selected]=nil;selected()
end
local function finish()
    local limit=0
    while next(queue) do
        local pending=false
        for _,t in pairs(queue) do if t-now<29 then pending=true;break end end
        if not pending then break end
        advance();limit=limit+1;assert(limit<300)
    end
end
function DigitalClock:_cancelMagicScan() end
-- This suite isolates the original read pass; recovery has its own end-to-end harness.
function DigitalClock:_startMagicRecovery() return false end
function DigitalClock:_magicOnline() return self.online end
function DigitalClock:_magicRoute() return {iface="wlan0",prefix="192.168.99."} end
function DigitalClock:_magicRouteMatches(old)
    local current=self:_magicRoute()
    return old and current.iface==old.iface and current.prefix==old.prefix
end
function DigitalClock:_magicSceneStillMatches() return false end
function DigitalClock:_panelRedraw() self.whole=(self.whole or 0)+1 end
function DigitalClock:_resetReturnTimer() end
function DigitalClock:_magicSceneNotice(msg) self.notice=msg end
'''
prefix=prefix.replace("local MAGIC_LAYOUT={device={x=36,y=210,w=447,h=121,step=142}}", source[source.index("local MAGIC_LAYOUT="):source.index("function DigitalClock:_redrawMagicReadings")])
parts = [prefix,"function DigitalClock:_themeSpec() return {id=\"classic\"} end"]
for name in ("_invalidateMagicStates","_cancelMagicRead","_cancelMagicRefresh",
             "_magicVisible","_applyMagicReading"):
    parts.append(extract(name))
parts.append(extract("magicDisplayKey", True))
for name in ("_queueMagicRead","_startMagicRefresh","_refreshMagicAfterInteraction",
             "_cancelMagicOperation","_magicOperationReady","_startMagicOperation",
             "_redrawMagicReadings"):
    parts.append(extract(name))
parts.append(r'''
local function make()
    now,queue,dirty,created=0,{},{},{}
    return setmetatable({panel_open=true,page=2,settings_open=false,online=true,
        scene=0,dimen={x=0,y=0,w=1024,h=758},lights={{},{},{}},
        magic_registry={["1"]={ip="192.168.99.10",mac="a"},["2"]={ip="192.168.99.11",mac="b"},["3"]={ip="192.168.99.12",mac="c"}}},
        {__index=DigitalClock})
end
local d=make()
d:_startMagicRefresh()
assert(#created==0,"deadline must not start before initial paint")
advance();assert(#created==3,"parallel sockets must open on same tick")
advance();assert(d.lights[2].on and d.lights[3].on and d.lights[1].on==nil)
assert(d.magic_refresh,"offline device must not delay other states")
assert(now<0.2,"healthy devices must be ready before offline deadline in model")
assert(d.whole==1,"no additional whole-panel redraw while polling")
finish()
assert(now<2.7 and d.magic_status:find("2/3 OK",1,true))
assert(d.lights[1].status=="Indisponível")
assert(not d.magic_refresh and not d.magic_refresh_jobs)
for _,j in ipairs(created) do assert(j.closed) end
assert(dirty[#dirty].mode=="flashui" and dirty[#dirty].region.w<1024)
print("OK: paralelo, parcial, timeout, limpeza regional")

d=make();d:_startMagicRefresh();advance();advance()
local old=d.magic_refresh
local calls=0
d:_startMagicOperation(function() calls=calls+1 end,1)
assert(not d.magic_operation and d.magic_refresh==old)
d:_startMagicOperation(function() calls=calls+1 end,2)
assert(d.magic_operation and not d.magic_refresh and not d.magic_refresh_jobs)
for _,j in ipairs(created) do assert(j.closed) end
old();assert(calls==0)
d:_startMagicOperation(function() calls=calls+100 end,3)
advance();assert(calls==1 and not d.magic_operation and d.magic_refresh)
finish();assert(calls==1)
print("OK: prioridade individual confirmada, sem duplicacao, retomada de consulta")

d=make();d:_startMagicRefresh();advance()
d:_startMagicOperation(function() error("group must not start") end)
assert(not d.magic_operation and d.magic_refresh)
d.page=3;d:_cancelMagicRefresh()
assert(not next(queue) and not d.magic_refresh_jobs)
for _,j in ipairs(created) do assert(j.closed) end
print("OK: bloqueio de grupo durante consulta; cancelamento por navegacao")

d=make();d:_startMagicRefresh();advance()
d.magic_registry["2"]={ip="192.168.99.21",mac="b"};finish()
assert(d.magic_status=="Cadastro alterado" and not d.magic_refresh)
for _,j in ipairs(created) do assert(j.closed) end
d=make();d:_startMagicRefresh();advance();d.online=false;finish()
assert(d.magic_status=="Consulta interrompida" and not d.magic_refresh)
for _,j in ipairs(created) do assert(j.closed) end
print("OK: alteracao de cadastro e perda de rede fecham sockets")

d=make();d.magic_registry["3"].mac="wrong"
d:_startMagicRefresh();finish()
assert(d.lights[3].on==nil and d.lights[3].status=="Identidade não confirmada")
assert(d.magic_status:find("1/3 OK",1,true))
print("OK: MAC divergente nao confirma dispositivo")

d=make();d:_startMagicRefresh();finish()
d:_startMagicRefresh(true)
finish()
assert(d.whole==1,"readback preserves layout and uses only regional updates")
assert(dirty[#dirty].mode=="flashui")
print("OK: readback regional sem redesenho integral")
local timer=assert(d.magic_next_read)
local n=#dirty
advance();finish()
assert(d.magic_next_read and d.magic_next_read~=timer and #dirty==n)
state={on=false,model=0x33,r=255,g=255,b=255,mode=0x61}
advance();finish();assert(d.lights[2].on==false and #dirty>n)
local stale=d.magic_next_read
d.page=3;d:_cancelMagicRefresh();assert(not next(queue));stale();assert(not next(queue))
print("OK: consulta periodica somente na pagina, sem repintura quando identico, alteracao externa detectada")
''')
runner = shutil.which("luajit") or shutil.which("texlua") or shutil.which("lua")
assert runner, "Lua interpreter required"
with tempfile.TemporaryDirectory() as work:
    script = Path(work) / "test.lua"
    script.write_text("\n".join(parts))
    subprocess.run([runner, str(script)], check=True, timeout=15)

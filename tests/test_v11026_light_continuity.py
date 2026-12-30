"""Actual frontlight routines, simulated KOReader power interface and callbacks."""
from pathlib import Path
import re, shutil, subprocess, tempfile
src=(Path(__file__).resolve().parents[1]/"ksd-main.lua").read_text()
def fn(name):
    m=re.search(r"^function DigitalClock:"+re.escape(name)+r"\([^\n]*\)\n.*?^end[ \t]*$",src,re.M|re.S)
    assert m,name
    return m.group()
parts=[r'''
local DigitalClock,Device,UIManager,Geom,logger={},{},{},{},{}
local wall={year=2026,yday=364,hour=22,min=0}
local epoch=10000
local os={date=function()return wall end,time=function() return epoch end}
local queue,writes,dirty,fail,read_error
function Device:hasFrontlight()return true end
function UIManager:scheduleIn(delay,cb) assert(not queue[cb]);queue[cb]=delay end
function UIManager:unschedule(cb)queue[cb]=nil end
function UIManager:setDirty(_,mode,region)assert(mode=="ui" and region);dirty=dirty+1 end
function Geom:new(x)return x end
function logger.warn()end
function DigitalClock:_solarTimes()return 360,1140 end
local function new(auto)
    queue,writes,dirty,fail,read_error={},0,0,false,false
    local p={fl_min=0,fl_max=24,actual=0}
    function p:setIntensity(n)
        writes=writes+1
        if fail then self.actual=1;error("partial hardware write") end
        self.actual=n
    end
    function p:turnOffFrontlight()self:setIntensity(0) end
    function p:frontlightIntensity()if read_error then error("read failed") end;return self.actual end
    return setmetatable({panel_open=true,settings_open=true,return_suspended=false,preview={theme="classic",brightness_auto=auto,brightness=55},dimen={w=1024,h=758},powerd=p},{__index=DigitalClock})
end
local function step(cb)queue[cb]=nil;cb() end
local function drainRamp(d)
    for i=1,30 do if not d.light_ramp then return end;step(d.light_ramp) end
    error("ramp did not terminate")
end
''',fn("_applyFrontlight"),src[src.index("local LIGHT_EVENING"):src.index("function DigitalClock:_restoreWeatherCache")],r'''
local failures=0
local function case(name,callback)
    local ok,err=pcall(callback);print((ok and "OK: " or "FAIL: ")..name)
    if not ok then failures=failures+1;print(err) end
end
case("automatic: reconcile a changed device reading at an unchanged target",function()
    local d=new(true);d:_syncAutoLight();assert(d.frontlight_percent==10 and d.powerd.actual==2)
    d.powerd.actual=0;d:_syncAutoLight();drainRamp(d)
    assert(d.frontlight_percent==10 and d.powerd.actual==2)
    local n=writes;d:_syncAutoLight();assert(writes==n and not next(queue))
end)
case("automatic: unknown reading must not report stale success",function()
    local d=new(true);d:_syncAutoLight();read_error=true;d:_syncAutoLight()
    assert(d.frontlight_percent==nil and not next(queue))
    read_error=false;d:_syncAutoLight();assert(d.frontlight_percent==10 and d.powerd.actual==2)
end)
case("manual: failed adjustment invalidates the confirmed level and retries retained preference",function()
    local d=new(false);assert(d:_setLightPercent(55))
    fail=true;assert(not d:_setLightPercent(65))
    assert(d.frontlight_percent==nil and d.preview.brightness==55)
    fail=false;d:_syncAutoLight();assert(d.frontlight_percent==55 and d.powerd.actual==13)
    local n=writes;d:_syncAutoLight();assert(writes==n and not next(queue))
end)
case("manual: initial or resume failure recovers on the existing sync",function()
    local d=new(false);fail=true;assert(not d:_setLightPercent(55))
    fail=false;d:_syncAutoLight();assert(d.frontlight_percent==55 and d.powerd.actual==13)
end)
case("suspended or closed panel cannot retry manual or run stale boost and ramp",function()
    local d=new(false);d.return_suspended=true;d:_syncAutoLight();assert(writes==0)
    d.return_suspended=false;d.panel_open=false;d:_syncAutoLight();assert(writes==0)
    d=new(true);d:_syncAutoLight();d:_brightnessActivity()
    local boost,ramp=assert(d.light_boost),assert(d.light_ramp)
    d:_cancelAutoLight();d.return_suspended=true
    local n=writes;boost();ramp();d:_syncAutoLight();assert(writes==n and not next(queue))
end)
assert(failures==0,tostring(failures).." failing light continuity scenarios")
''']
runner=next(shutil.which(x) for x in ("luajit","texlua","lua") if shutil.which(x))
with tempfile.TemporaryDirectory() as tmp:
    f=Path(tmp)/"test.lua";f.write_text("\n".join(parts))
    subprocess.run([runner,str(f)],check=True,timeout=15)

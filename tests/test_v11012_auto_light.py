"""Execute actual Lua policy, timer, frontlight and settings handlers against a deterministic backend."""
import re
import shutil
import subprocess
import tempfile
from pathlib import Path
source=(Path(__file__).resolve().parents[1]/"ksd-main.lua").read_text()
def extract(name,local=False):
    prefix="local function " if local else "function DigitalClock:"
    result=re.search(r"^"+re.escape(prefix+name)+r"\([^\n]*\)\n.*?^end[ \t]*$",source,re.M|re.S)
    assert result,name
    return result.group()

start=source.index("local LIGHT_EVENING")
end=source.index("function DigitalClock:_restoreWeatherCache",start)
layout=source[source.index("local SETTINGS_LAYOUT="):source.index("local MAGIC_LAYOUT=")]
parts=[r'''
local DigitalClock={}
local base=1766088000
local wall={year=2026,yday=352,hour=12,min=0}
local elapsed=0
local os={date=function() return wall end,time=function() return base+math.floor(elapsed) end}
local UIManager,Device,Geom,logger={},{},{},{}
local queue,writes,dirty,notices={},{},{},{}
local fail=false
function UIManager:scheduleIn(delay,cb) queue[cb]=elapsed+delay end
function UIManager:unschedule(cb) queue[cb]=nil end
function UIManager:setDirty(_,mode,region) assert(mode=="ui" and region);dirty[#dirty+1]=region end
function UIManager:show(v) notices[#notices+1]=v end
function logger.warn() end
function Device:hasFrontlight() return true end
function Geom:new(v) return v end
local InfoMessage={new=function(_,v) return v end}
local WEATHER_LAT,WEATHER_LON="-23.55","-46.63"
local function advance(delta)
    local dest=elapsed+delta
    while true do
        local soon,cb=dest+1,nil
        for fn,due in pairs(queue) do if due<=dest and due<soon then soon,cb=due,fn end end
        if not cb then break end
        elapsed=soon;queue[cb]=nil;cb()
    end
    elapsed=dest
end
local function count() local n=0;for _ in pairs(queue) do n=n+1 end;return n end
local function at(min) wall.hour=math.floor(min/60);wall.min=min%60 end
local function weather(d,code,age)
    d.forecast_stamp=os.time()-(age or 0)
    d.forecast={current={[3]=tostring(code)}}
end
local function make()
    elapsed,queue,writes,dirty,notices,fail=0,{},{},{},{},false
    local powerd={fl_max=24,fl_min=0,actual=0}
    function powerd:setIntensity(n) if fail then error("device error") end;self.actual=n;writes[#writes+1]=n end
    function powerd:turnOffFrontlight() self:setIntensity(0) end
    function powerd:frontlightIntensity() return self.actual end
    local d=setmetatable({panel_open=true,settings_open=false,return_suspended=false,
        preview={theme="classic",brightness_auto=true,brightness=55,night_mode="auto",wifi=true,interval=15,timeout=60},
        powerd=powerd,dimens={w=1024,h=758},dimen={w=1024,h=758},page=1},{__index=DigitalClock})
    return d
end
''',extract("solarMinutes",True),extract("_solarTimes"),extract("_updateNightTheme"),extract("defaultPreferences",True),extract("_applyFrontlight"),source[start:end],layout]
parts.append(r'''
function DigitalClock:_handleMagicControlsTap() return false end
function DigitalClock:_magicVisible() return false end
function DigitalClock:_cancelMagicScan() end
function DigitalClock:_cancelMagicRefresh() end
function DigitalClock:_resetReturnTimer() end
function DigitalClock:_panelRedraw() end
function DigitalClock:_savePreferences() self.saves=(self.saves or 0)+1 end
''')
parts += [extract("onPanelTap"),extract("onPanelSwipe"),extract("onPanelHold")]
parts.append(r'''
assert(defaultPreferences().brightness_auto and defaultPreferences().brightness==30)
local d=make()
local rise,set=d:_solarTimes(wall)
assert(rise>240 and rise<480 and set>1050 and set<1200)
local function expect(min,level)
    at(min);d:_syncAutoLight();advance(1)
    assert(d.frontlight_percent==level,("minute %d expected %d got %s"):format(min,level,tostring(d.frontlight_percent)))
    assert(d.powerd.actual==math.floor(24*level/100+0.5))
end
weather(d,3)
expect(rise-1,10);expect(rise,10);expect(set-91,10);expect(set-90,30)
assert(#writes==5 and #dirty==0)
advance(2);weather(d,0)
expect(set-80,30);expect(set-79,30) -- minute tick is not a second clear reading
advance(2);weather(d,2)
expect(set-70,10)
weather(d,61);advance(2);weather(d,61);expect(set-60,30)
weather(d,3,3601);expect(set-59,10)
expect(set-1,10);expect(set,30);expect(1259,30);expect(1260,10);expect(1439,10);expect(0,10)
assert(d.preview.brightness==55 and not d.saves and count()==0)
d.preview.night_mode="day";expect(1320,10);d.preview.night_mode="night";expect(720,10)
print("OK: day/sunrise, twilight boundary, cloud/rain, two clear samples, stale/offline, sunset, 21h, midnight, theme independence and hardware rounding")
d=make();at(1260);d:_syncAutoLight()
d:onPanelTap(nil,{pos={x=10,y=10}})
local old=d.light_boost;advance(1)
assert(d.frontlight_percent==30 and count()==1)
advance(19);d:onPanelSwipe(nil,{direction="west"})
assert(old~=d.light_boost and queue[old]==nil)
old();assert(d.frontlight_percent==30)
advance(10);d:_syncAutoLight();advance(19)
assert(d.frontlight_percent==30)
advance(1.8);assert(d.frontlight_percent==10 and count()==0)
-- 30s after last gesture, not 30s from first gesture; minute tick does not extend.
d.page=1;d:onPanelTap(nil,{pos={x=10,y=10}});advance(1)
assert(d.frontlight_percent==30)
d.settings_open=true
local function tap(x,y) d:onPanelTap(nil,{pos={x=x,y=y}}) end
tap(950,438) -- disabled plus
assert(d.preview.brightness==55 and not d.saves)
tap(945,490) -- sixth settings card off, restores saved manual
assert(d.preview.brightness_auto==false and d.frontlight_percent==55 and d.saves==1 and count()==0)
tap(950,438)
assert(d.preview.brightness==65 and d.frontlight_percent==65 and d.saves==2)
d:_syncAutoLight();advance(60);assert(d.frontlight_percent==65 and count()==0)
tap(945,490);advance(3)
assert(d.preview.brightness_auto and d.frontlight_percent==10 and d.preview.brightness==65 and d.saves==3)
assert(#dirty>0 and dirty[#dirty].y==350 and dirty[#dirty].h<=176)
print("OK: activity restarts timer, ignores stale callback, auto slider locked, manual preserved, auto recovers, localized settings redraw only")
d=make();at(1320);d:_syncAutoLight();d:_brightnessActivity()
local ramp,boost=d.light_ramp,d.light_boost
assert(ramp and boost)
d:_cancelAutoLight();d.return_suspended=true
local n=#writes;boost();ramp();advance(40)
assert(#writes==n and count()==0)
d.return_suspended=false;d.frontlight_percent=nil;d:_syncAutoLight()
assert(d.frontlight_percent==10)
d:_brightnessActivity();advance(0.2);fail=true;advance(1)
assert(d.frontlight_percent==nil and not d.light_ramp)
fail=false;d:_syncAutoLight();assert(d.frontlight_percent==30)
d:_cancelAutoLight();d.panel_open=false;n=#writes;advance(60);assert(#writes==n and count()==0)
print("OK: suspend/close cancels both timers, resume recomputes, failure does not claim success, retry works")
''')
# Real lifecycle hooks and weather/minute update call sites.
for needle in [
    "self:_setupWeather()\n    self:_syncAutoLight()",
    'logger.dbg("updating flip clock...", os.time())\n        self:_syncAutoLight()',
    "self:_setWeatherText(label, self.weather_last_code)\n                self:_syncAutoLight()",
    "self.refresh_session=nil\n        self:_cancelWolDialog();self:_cancelWolMonitor()\n        self:_cancelAutoLight()",
    "if not active() then return end\n        self:_cancelAutoLight()\n        self:_cancelPanelCleanup()",
    "self.return_suspended = false\n        self.frontlight_percent=nil",
]:
    assert needle in source,needle
runner=next((shutil.which(s) for s in ("luajit","texlua","lua") if shutil.which(s)),None)
assert runner
with tempfile.TemporaryDirectory() as tmp:
    f=Path(tmp)/"test.lua";f.write_text("\n".join(parts))
    subprocess.run([runner,str(f)],check=True,timeout=15)

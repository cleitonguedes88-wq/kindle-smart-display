"""Exercise the actual temporal invalidation functions without a device."""
from pathlib import Path
import re, shutil, subprocess, tempfile
src = (Path(__file__).resolve().parents[1] / "ksd-main.lua").read_text()
def fn(name):
    m = re.search(r"^function DigitalClock:"+re.escape(name)+r"\([^\n]*\)\n.*?^end[ \t]*$", src, re.M|re.S)
    assert m, name
    return m.group()
parts = [r'''
local DigitalClock={}
local Geom={new=function(_,v) return v end}
local dirty,queue={},{}
local UIManager={}
function UIManager:setDirty(_,mode,region) dirty[#dirty+1]={mode=mode,region=region} end
function UIManager:scheduleIn(_,cb) queue[cb]=true end
function UIManager:unschedule(cb) queue[cb]=nil end
local WEATHER_RETRY=300
function DigitalClock:_weatherInterval() return 1800 end
function DigitalClock:_wifiConnected() return self.online end
''']
parts += [fn(name) for name in ("_weatherPresentationStale", "_dirtyTimedRegion", "_refreshTimedPage",
    "_refreshLightSetting","_clockStatusKeys","_cancelPanelCleanup","_schedulePanelCleanup","_panelRedraw")]
parts += [r'''
local now=os.time{year=2026,month=12,day=19,hour=12,min=5,sec=0}
local d=setmetatable({panel_open=true,page=3,settings_open=false,night_active=false,
  dimen={w=1024,h=758,x=7,y=9},visual_layout_key="3:false:false",preview={wifi=true,theme="classic"},
  online=true,forecast_stamp=now-60,powerd={getCapacity=function() return 87 end}}, {__index=DigitalClock})
local function tick(n)
  dirty={};d:_refreshTimedPage(n);return dirty
end
local function full()
  assert(#dirty==1 and dirty[1].mode=="ui" and dirty[1].region==d.dimen)
end
local function header()
  assert(#dirty==1 and dirty[1].mode=="ui")
  local r=dirty[1].region
  assert(r.x==d.dimen.x and r.y==d.dimen.y and r.w==d.dimen.w and r.h==math.ceil(((d.page==3 or d.page==4 or d.page==5) and d.preview.theme=="classic" and 81 or 66)*d.dimen.h/758))
end
tick(now);full()
for i=1,20 do tick(now+i*60);header() end
-- Boundary effects must still redraw, including stale, future or missing data.
tick(now+2100);full();tick(now+2160);header()
d.forecast_stamp=now+2160;tick(now+2160);full()
tick(now+2220);header()
d.online=false;tick(now+2280);full()
d.online=true;tick(now+2340);full()
d.forecast_stamp=now+5000;tick(now+2400);full()
assert(d:_weatherPresentationStale(now+2400,true))
assert(select(2,d:_clockStatusKeys(now+2400)):match(":true$"))
d.forecast_stamp=now+3000;tick(now+3300);full();tick(now+3360);header()
-- Fresh data, hourly rollover, unchanged minute and next-day rollover.
d.forecast_stamp=now+3300;tick(now+3300);full()
tick(now+3360);header()
d.visual_weather_text="Nublado (ant.)";tick(now+3420);full()
d.visual_weather_text="Nublado";tick(now+3480);full()
d.page=4;d:_panelRedraw();assert(d.visual_forecast_tick_key==nil)
tick(now+3480);full();tick(now+3540);header()
d.forecast_stamp=nil;tick(now+3600);full();tick(now+3660);header()
tick(now+12*3600);full()
-- Classic invalidates only the header, footer and visible status.
d.settings_open=true;d:_panelRedraw();tick(now)
local function regions(expected)
  assert(#dirty==#expected)
  for i,r in ipairs(expected) do
    local got=dirty[i].region
    assert(dirty[i].mode=="ui" and got.x==7+r[1] and got.y==9+r[2] and got.w==r[3] and got.h==r[4])
  end
end
regions({{0,0,1024,81},{34,710,391,36}})
dirty={};d:_refreshLightSetting();regions({{27,350,970,176}})
d.settings_menu="system";d:_panelRedraw();tick(now)
regions({{0,0,1024,81},{27,195,476,108},{34,710,391,36}})
dirty={};d:_refreshLightSetting();assert(#dirty==0)
d.settings_menu="climate";d:_panelRedraw();tick(now)
regions({{0,0,1024,81},{27,195,970,108},{34,710,391,36}})
dirty={};d:_refreshLightSetting();assert(#dirty==0)
d.settings_menu=nil;d.theme_picker=true;tick(now);regions({{0,0,1024,66}})
dirty={};d:_refreshLightSetting();assert(#dirty==0)
d.theme_picker=false;d.preview.theme="editorial";tick(now)
regions({{0,0,1024,66},{34,289,469,67},{34,443,469,67},{34,710,391,36}})
dirty={};d:_refreshLightSetting();regions({{34,518,957,88}})
d.preview.theme="classic"
d.dimen={x=2,y=3,w=758,h=560};tick(now)
for _,v in ipairs(dirty) do local r=v.region; assert(r.x>=2 and r.y>=3 and r.x+r.w<=760 and r.y+r.h<=563) end
-- Full repaint still available on theme change and navigation.
d.settings_open=false;d.page=3;d.night_active=true
d:_panelRedraw(true);assert(d.visual_forecast_tick_key==nil and dirty[#dirty].mode=="full")
tick(now);full();tick(now+60);header()
d.page=2;tick(now);header();d.page=5;tick(now);header()
print("OK: timed regions, daily/hour and weekly/day boundaries, stale/future/offline, theme, dimensions and settings")
print("OK: classic settings regional updates and Editorial preserved")
''']
# Assert the integration points, not just the isolated functions.
assert 'self:_refreshTimedPage(os.time())' in src
assert 'elseif self.settings_open then self:_dirtyTimedRegion(34,710,391,36) end' in src
# Both implementations must use a live connection observation at paint time.
# The stage 4C implementation scopes the observation to a single paint.
assert ('local stale=self:_weatherPresentationStale(os.time(),self:_wifiConnected())' in src
        or ('stale=self:_weatherPresentationStale(os.time(),connected())' in src
            and 'if not sampled then online=self:_wifiConnected();sampled=true end' in src
            and 'local sampled,online=false,nil' in src))
runner = next(shutil.which(x) for x in ("luajit","texlua","lua") if shutil.which(x))
with tempfile.TemporaryDirectory() as tmp:
    script=Path(tmp)/"timed.lua"; script.write_text("\n".join(parts))
    subprocess.run([runner,str(script)],check=True,timeout=15)

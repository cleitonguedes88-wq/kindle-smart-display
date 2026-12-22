"""Theme migration, persistence, local touch routing and E-Ink invalidation."""
import re, shutil, subprocess, tempfile
from pathlib import Path
src=(Path(__file__).resolve().parents[1]/"ksd-main.lua").read_text()
def fn(name,local=False):
    m=re.search(r"^"+re.escape(("local function " if local else "function DigitalClock:")+name)+r"\([^\n]*\)\n.*?^end[ \t]*$",src,re.M|re.S)
    assert m,name
    return m.group()
parts=[r'''
local DigitalClock={}
local Geom={new=function(_,v)return v end}
local saved,writes,dirty,notices,queue,fail={},0,{},{},{},false
local UIManager,logger={},{warn=function() end}
function UIManager:setDirty(_,mode,region) dirty[#dirty+1]={mode,region} end
function UIManager:show(msg) notices[#notices+1]=msg end
function UIManager:scheduleIn(_,fn) queue[fn]=true end
function UIManager:unschedule(fn) queue[fn]=nil end
local InfoMessage={new=function(_,x)return x end}
local LuaSettings={}
local store={}
function store:readSetting(k) return saved[k] end
function store:saveSetting(k,v) saved[k]=v;writes=writes+1 end
function store:flush() return not fail end
function LuaSettings:open() return store end
local DataStorage={getSettingsDir=function() return "/tmp" end}
function DigitalClock:_cancelMagicScan() end
function DigitalClock:_cancelMagicRefresh() end
function DigitalClock:_cancelWolMonitor() end
function DigitalClock:_magicVisible() return false end
function DigitalClock:_handleMagicControlsTap() return false end
function DigitalClock:_brightnessActivity() self.activity=(self.activity or 0)+1 end
function DigitalClock:_clearPainterCache() self.clears=(self.clears or 0)+1 end
function DigitalClock:_updateNightTheme() return false end
''',src[src.index("local KSD_THEMES="):src.index("local function defaultPreferences()")],
fn("defaultPreferences",True),fn("_loadPanelPreferences"),fn("_savePanelSettings"),fn("_savePreferences"),fn("_selectTheme"),
fn("_updateClockRegions"),re.search(r"^local CLOCK_CARD=.+$",src,re.M).group(),fn("_updateClockDigits"),
fn("_cancelReturnTimer"),fn("_resetReturnTimer"),fn("_cancelPanelCleanup"),fn("_schedulePanelCleanup"),fn("_panelRedraw"),
src[src.index("local SETTINGS_LAYOUT="):src.index("local WOL_LAYOUT=")],fn("onPanelTap"),fn("onPanelSwipe"),fn("_dirtyTimedRegion"),fn("_refreshTimedPage"),
r'''
local function new(wh)
    local d=setmetatable({panel_open=true,settings_open=true,page=1,
        dimen={x=7,y=9,w=wh and wh[1] or 1024,h=wh and wh[2] or 758}}, {__index=DigitalClock})
    d:_loadPanelPreferences();d:_updateClockRegions();return d
end
local function tap(d,x,y)
    assert(d:onPanelTap(nil,{pos={x=7+x*d.dimen.w/1024,y=9+y*d.dimen.h/758}}))
end
local function openThemes(d)
    local b=d.preview.theme=="classic" and SETTINGS_LAYOUT.classic.menus.themes or SETTINGS_LAYOUT.theme
    tap(d,b.x+b.w/2,b.y+b.h/2)
end
saved.preferences={wifi=false,night_mode="night",brightness=55,brightness_auto=true,timeout=120,interval=15}
local d=new()
assert(d.preview.theme=="classic" and d.preview.wifi==false and d.preview.night_mode=="night" and d.preview.brightness==55 and d.preview.timeout==120)
assert(writes==0)
local before=d.preview
openThemes(d);assert(d.theme_picker and d.settings_open and d.page==1 and writes==0)
tap(d,745,300);assert(d.preview.theme=="editorial" and d.page==1 and not d.settings_open and not d.theme_picker)
assert(writes==1 and d.clears==1 and not d.preferences_unsaved and dirty[#dirty][1]=="full")
assert(d.preview==before and d.preview.wifi==false and d.preview.brightness==55 and d.preview.brightness_auto==true and d.preview.night_mode=="night" and d.preview.timeout==120 and d.preview.interval==15)
assert(saved.preferences.theme=="editorial" and saved.preferences~=d.preview)
assert(d.weather_dimen.y==9+448 and d.weather_dimen.h==264 and d.date_dimen.y==9+350)
d=new();assert(d.preview.theme=="editorial")
d.last_digit_time="1250";local n,r=d:_updateClockDigits("1251")
assert(n==1 and r.x==47 and r.y==77 and r.w==944 and r.h==280)
assert(d:_updateClockDigits("1251")==0)
openThemes(d);tap(d,500,655);assert(d.settings_open and not d.theme_picker and writes==1)
openThemes(d);d:onPanelSwipe(nil,{direction="north"});assert(d.settings_open and not d.theme_picker)
openThemes(d);local timer=d.returnTimer;assert(timer and queue[timer]);timer()
assert(d.page==1 and not d.settings_open and not d.theme_picker and not d.settings_menu)
d.settings_open=true;openThemes(d)
dirty={};d:_refreshTimedPage(os.time());assert(#dirty==1 and dirty[1][2].h==66)
tap(d,230,300);assert(d.preview.theme=="classic" and writes==2 and d.weather_dimen.y==577)
d.last_digit_time="1250";n,r=d:_updateClockDigits("1251")
assert(n==1 and r.x==777 and r.h==513)
d.settings_open=true;tap(d,510,600);assert(d.settings_menu=="system" and d.returnTimer)
local cb=d.returnTimer;cb();assert(not d.settings_menu and not d.settings_open and d.page==1)
d:onPanelSwipe(nil,{direction="south"});assert(d.settings_open and not d.settings_menu)
saved.preferences.theme="malicious-or-unknown";d=new();assert(d.preview.theme=="classic" and not d:_selectTheme("malicious-or-unknown"))
saved.preferences.theme={id="editorial"};d=new();assert(d.preview.theme=="classic")
fail=true;d.settings_open=true;openThemes(d);tap(d,745,300)
assert(d.preview.theme=="editorial" and d.preferences_unsaved and #notices==1)
fail=false;assert(d:_savePreferences() and not d.preferences_unsaved)
for _,wh in ipairs({{758,560},{768,576},{1280,960}}) do
    d=new(wh);d.last_digit_time="1200";local count,region=d:_updateClockDigits("1201")
    assert(count==1 and region.x>=7 and region.y>=9 and region.x+region.w<=7+wh[1] and region.y+region.h<=9+wh[2])
    openThemes(d);tap(d,230,300);assert(d.preview.theme=="classic")
    d.settings_open=true;openThemes(d);tap(d,745,300);assert(d.preview.theme=="editorial")
end
print("OK: default/migration, persist, invalid IDs, save failure/retry, exact touch routing, cancel/timeout, theme-specific dirty regions, four resolutions")
''']
runner=next(shutil.which(x) for x in ("luajit","texlua","lua") if shutil.which(x))
with tempfile.TemporaryDirectory() as tmp:
    f=Path(tmp)/"themes-settings.lua";f.write_text("\n".join(parts))
    subprocess.run([runner,str(f)],check=True,timeout=15)

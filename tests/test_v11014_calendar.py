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
local writes,notices,dirty,store_data=0,0,0,{}
local LuaSettings,UIManager,logger,DataStorage,InfoMessage={},{},{warn=function()end},{getSettingsDir=function()return "/tmp" end},{new=function(_,v)return v end}
function UIManager:show(_)notices=notices+1 end
function UIManager:setDirty(_,mode,_)assert(mode=="full");dirty=dirty+1 end
function LuaSettings:open(_)return {
 readSetting=function(_,k)return store_data[k] end,
 saveSetting=function(_,k,v)store_data[k]=v;writes=writes+1 end,
 flush=function()return true end}end
function DigitalClock:_clearPainterCache()self.clears=(self.clears or 0)+1 end
function DigitalClock:_updateClockRegions()self.region_updates=(self.region_updates or 0)+1 end
function DigitalClock:_resetReturnTimer()end
function DigitalClock:_panelRedraw(full)assert(full);dirty=dirty+1 end
local epoch
local realdate,realtime=os.date,os.time
local function set(y,m,d,h,min,sec)epoch=realtime{year=y,month=m,day=d,hour=h or 12,min=min or 0,sec=sec or 0}end
os.date=function(fmt,t)return realdate(fmt,t or epoch)end
os.time=function(t)return t and realtime(t) or epoch end
''',src[src.index("local KSD_THEMES="):src.index("local function defaultPreferences()")],
fn("defaultPreferences",True),fn("_loadPanelPreferences"),fn("_savePanelSettings"),fn("_savePreferences"),fn("_selectTheme"),
r'''
local function new(saved)
  if saved then store_data.preferences=saved end
  local d=setmetatable({panel_open=true,page=1,dimen={w=1024,h=758}}, {__index=DigitalClock})
  d:_loadPanelPreferences();d:_syncSeasonalTheme(nil,true);return d
end
local function at(d,y,m,day,expected,h,min,sec)
  set(y,m,day,h,min,sec);d:_syncSeasonalTheme()
  assert(d.preview.theme==expected,table.concat({y,m,day,d.preview.theme,expected}," "))
  assert(d.normal_theme=="editorial")
end
set(2026,12,23,23,59,59)
local d=new({theme="editorial",wifi=false,brightness=55})
assert(d.preview.theme=="editorial" and d.normal_theme=="editorial" and writes==0)
at(d,2026,12,24,"natalino",0,0,0)
assert(d.clears==1 and d.region_updates==1)
at(d,2026,12,25,"natalino")
assert(d.clears==1)
assert(d:_savePreferences() and store_data.preferences.theme=="editorial" and store_data.preferences.brightness==55 and store_data.preferences.wifi==false)
d=new();assert(d.preview.theme=="natalino" and d.normal_theme=="editorial") -- restart in the window
at(d,2026,12,26,"editorial",0,0,0)
at(d,2026,12,30,"editorial",23,59,59)
at(d,2026,12,31,"editorial",0,0,0)
at(d,2027,1,1,"reveillon",23,59,59)
at(d,2027,1,2,"editorial",0,0,0)
-- Also test year recurrence and direct resume/date jumps.
at(d,2027,12,24,"natalino",0)
at(d,2028,1,1,"reveillon",0)
at(d,2028,1,2,"editorial",0)
at(d,2028,2,29,"carnival")
-- Manual seasonal preview expires at local midnight; never persists.
set(2028,3,1);local before=writes
assert(d:_selectTheme("reveillon") and d.preview.theme=="reveillon" and writes==before)
assert(d:_savePreferences() and store_data.preferences.theme=="editorial")
at(d,2028,3,2,"editorial",0,0,0)
-- Manual override respected during a festive day, resumed automatically the next day.
at(d,2028,12,24,"natalino")
assert(d:_selectTheme("editorial") and d.preview.theme=="editorial")
assert(not d:_syncSeasonalTheme())
at(d,2028,12,25,"natalino")
assert(d:_selectTheme("classic") and d.normal_theme=="classic" and d.preview.theme=="classic")
assert(store_data.preferences.theme=="classic")
set(2028,12,26);d:_syncSeasonalTheme();assert(d.preview.theme=="classic")
-- Migration from V1.10.13 with saved Natalino: no known former permanent theme.
d=new({theme="natalino"});assert(d.normal_theme=="classic" and d.preview.theme=="classic")
d=new({theme="invalid"});assert(d.preview.theme=="classic")
assert(not d:_selectTheme("invalid"))
set(2028,12,31);d=new({theme="classic"});assert(d.preview.theme=="classic")
set(2029,1,1);d:_syncSeasonalTheme();assert(d.preview.theme=="reveillon")
print("OK: annual recurrence, civil day boundaries, year rollover, leap day, missed dates, reboot, temporary override, persistence, migration")
''']
for needle in ['self:_syncSeasonalTheme(nil,true)','local seasonal_changed=self:_syncSeasonalTheme()','if self:_syncSeasonalTheme() then self:_panelRedraw(true)','self.autoRefreshTime()\n        self.autoRefreshDate()']:
    assert needle in src,needle
runner=next(shutil.which(x) for x in ("luajit","texlua","lua") if shutil.which(x))
with tempfile.TemporaryDirectory() as tmp:
    p=Path(tmp)/"calendar.lua";p.write_text("\n".join(parts));subprocess.run([runner,str(p)],check=True,timeout=15)

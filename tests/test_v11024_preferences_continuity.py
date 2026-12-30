"""Live preference/menu routines, simulated KOReader store and UI; no hardware or private dates."""
import re, shutil, subprocess, tempfile
from pathlib import Path
src=(Path(__file__).resolve().parents[1]/"ksd-main.lua").read_text()
def fn(name,local=False):
    m=re.search(r"^"+re.escape(("local function " if local else "function DigitalClock:")+name)+r"\([^\n]*\)\n.*?^end[ \t]*$",src,re.M|re.S)
    assert m,name
    return m.group()
parts=[r'''
local DigitalClock,UIManager,logger,LuaSettings,DataStorage,InfoMessage={},{},{warn=function()end},{},{getSettingsDir=function()return "/tmp" end},{new=function(_,v)return v end}
local memory,disk,queue,fail,failread,failrestore,notices,writes,flushes,closed={},{},{},nil,nil,false,0,0,0,0
local function copy(x)
    if type(x)~="table" then return x end
    local out={};for k,v in pairs(x) do out[k]=copy(v) end;return out
end
local store={}
function store:readSetting(k) if failread==k then error("read failed") end;return memory[k] end
function store:saveSetting(k,v)
    writes=writes+1
    if failrestore and failrestore==k and v==nil then return false end
    memory[k]=v
    if fail=="save" then fail=nil;return false end
    if fail=="save-error" then fail=nil;error("save exception") end
end
function store:flush()
    flushes=flushes+1
    if fail=="flush" then return false end
    if fail=="flush-error" then error("flush exception") end
    disk=copy(memory);return true
end
function LuaSettings:open()return store end
function UIManager:scheduleIn(delay,cb)assert(not queue[cb]);queue[cb]=delay end
function UIManager:unschedule(cb)queue[cb]=nil end
function UIManager:show(_)notices=notices+1 end
function UIManager:close(w)closed=closed+1;if w.onCloseWidget then w:onCloseWidget() end end
package.loaded["ui/widget/inputdialog"]={new=function(_,v)
    v.onShowKeyboard=function()end
    v.getInputText=function()return "12/03" end
    v.onCloseWidget=function()v.original_closed=true end
    return v
end}
function DigitalClock:_clearPainterCache()end
function DigitalClock:_updateClockRegions()end
function DigitalClock:_panelRedraw()self.redraw=(self.redraw or 0)+1 end
function DigitalClock:_updateNightTheme()return false end
function DigitalClock:_cancelMagicScan()end
function DigitalClock:_cancelMagicRefresh()end
function DigitalClock:_cancelWolMonitor()end
function DigitalClock:_magicVisible()return false end
function DigitalClock:_handleMagicControlsTap()return false end
function DigitalClock:_brightnessActivity()self.activity=(self.activity or 0)+1 end
function DigitalClock:onTapClose()self.closed=true;return true end
''',src[src.index("local KSD_THEMES="):src.index("local function defaultPreferences()")],
fn("defaultPreferences",True),fn("_loadPanelPreferences"),fn("_savePanelSettings"),fn("_savePreferences"),fn("_saveBirthday"),fn("_closeBirthdayDialog"),fn("_showBirthdayDialog"),fn("_preferencesStatus"),fn("_cancelReturnTimer"),fn("_resetReturnTimer"),fn("onPanelSwipe"),fn("onPanelHold"),
src[src.index("local SETTINGS_LAYOUT="):src.index("local WOL_LAYOUT=")],fn("onPanelTap"),
r'''
local function new(saved)
    memory=copy(saved or {});disk=copy(memory);queue={};fail=nil;failread=nil;failrestore=false;notices,writes,flushes,closed=0,0,0,0
    local d=setmetatable({panel_open=true,settings_open=true,page=1,dimen={w=1024,h=758}}, {__index=DigitalClock})
    d:_loadPanelPreferences();return d
end
local function tap(d,x,y)assert(d:onPanelTap(nil,{pos={x=x,y=y}}))end
local function count()local n=0;for _ in pairs(queue) do n=n+1 end;return n end
local function picker(d)d.theme_picker=true;d.festive_picker=true;d.theme_picker_page=2 end
local errors=0
local function check(label,f)
    local ok,err=pcall(f);if not ok then errors=errors+1;print("FAIL "..label..": "..tostring(err)) else print("OK "..label) end
end
check("failed preferences cannot leak through unrelated flush",function()
    local d=new({preferences={theme="classic",wifi=true},other={x=1}})
    d.preview.wifi=false;fail="flush";assert(not d:_savePreferences() and d.preferences_unsaved)
    assert(memory.preferences.wifi==true and disk.preferences.wifi==true)
    fail=nil;assert(d:_savePanelSettings("weather_cache",{stamp=100}))
    assert(disk.preferences.wifi==true and disk.other.x==1 and d.preview.wifi==false)
    assert(d:_savePreferences() and not d.preferences_unsaved and disk.preferences.wifi==false)
    d.preview.wifi=true;assert(disk.preferences.wifi==false)
end)
check("failed birthday creation and removal cannot be committed by another save",function()
    local d=new();fail="flush-error"
    assert(not d:_saveBirthday("brother",{month=3,day=12}));assert(memory.festive_birthdays==nil and d.birthdays.brother==nil)
    fail=nil;assert(d:_savePreferences() and disk.festive_birthdays==nil)
    assert(d:_saveBirthday("brother",{month=3,day=12}));fail="flush"
    assert(not d:_saveBirthday("brother",nil) and memory.festive_birthdays.brother.day==12)
    fail=nil;assert(d:_savePreferences() and disk.festive_birthdays.brother.day==12)
end)
check("save exceptions, read failures, failed restoration stop later writes",function()
    local d=new({preferences={theme="classic"}})
    for _,f in ipairs({"save","save-error"}) do
        fail=f;assert(not d:_savePanelSettings("other",{}));assert(memory.other==nil)
    end
    failread="other";local n=writes;assert(not d:_savePanelSettings("other",{}) and writes==n)
    failread=nil;fail="flush";failrestore="other"
    assert(not d:_savePanelSettings("other",{}) and not d.persistence)
    fail=nil;local n=flushes;assert(not d:_savePanelSettings("preferences",{}) and flushes==n)
end)
check("birthday read error prevents overwriting unobserved data",function()
    local d=new({preferences={theme="editorial",timeout=120},festive_birthdays={brother={month=3,day=12}}})
    failread="festive_birthdays";d:_loadPanelPreferences()
    assert(d.preview.timeout==120 and d.normal_theme=="editorial" and not d.persistence)
    assert(not d:_saveBirthday("brother",nil) and disk.festive_birthdays.brother.day==12)
end)
check("dialog blocks underlying gestures; external close releases one timer",function()
    local d=new();picker(d);d:_resetReturnTimer();assert(count()==1)
    d:_showBirthdayDialog("brother");local dialog=assert(d.birthday_dialog);assert(count()==0)
    local stale=dialog.buttons[1][3].callback
    assert(d:onPanelSwipe(nil,{direction="north"}) and d.festive_picker)
    assert(d:onPanelHold() and not d.closed)
    tap(d,750,665);assert(d.theme_picker_page==2 and d.birthday_dialog==dialog and count()==0)
    UIManager:close(dialog);assert(dialog.original_closed and not d.birthday_dialog and count()==1)
    stale();assert(not d.birthdays.brother and count()==1)
    d:_showBirthdayDialog("brother");dialog=d.birthday_dialog
    dialog.buttons[1][3].callback();assert(d.birthdays.brother.day==12 and not d.birthday_dialog and count()==1)
    local cb=d.returnTimer;cb();assert(not d.settings_open and not d.theme_picker and d.page==1)
end)
check("suspended gestures cannot navigate, write or change light",function()
    local d=new();d.settings_menu="system";d.return_suspended=true
    tap(d,700,350);assert(d.preview.startup and writes==0 and not d.activity)
    assert(d:onPanelSwipe(nil,{direction="north"}) and d.settings_menu=="system")
    assert(d:onPanelHold() and not d.closed)
    picker(d);d:_showBirthdayDialog("brother");assert(not d.birthday_dialog)
end)
check("normal submenu navigation, persistence and timeout remain intact",function()
    local d=new()
    tap(d,500,600);assert(d.settings_menu=="system" and count()==1)
    tap(d,700,350);assert(not d.preview.startup and disk.preferences.startup==false and count()==1)
    tap(d,500,500);assert(d.preview.timeout==120 and disk.preferences.timeout==120 and queue[d.returnTimer]==120 and count()==1)
    assert(d:onPanelSwipe(nil,{direction="north"}) and not d.settings_menu and d.settings_open)
    assert(d:onPanelSwipe(nil,{direction="north"}) and not d.settings_open and count()==0)
end)
assert(errors==0,errors.." preference/menu regression(s)")
''']
runner=next(shutil.which(x) for x in ("luajit","texlua","lua") if shutil.which(x))
with tempfile.TemporaryDirectory() as tmp:
    p=Path(tmp)/"preferences.lua";p.write_text("\n".join(parts))
    subprocess.run([runner,str(p)],check=True,timeout=15)

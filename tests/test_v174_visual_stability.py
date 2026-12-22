"""Actual Lua menu state/geometry, scoped palette, and debounced refresh lifecycle."""
import re, shutil, subprocess, tempfile
from pathlib import Path
source=(Path(__file__).resolve().parents[1]/"ksd-main.lua").read_text()
def extract(name,local=False):
    prefix="local function " if local else "function DigitalClock:"
    match=re.search(r"^"+re.escape(prefix+name)+r"\([^\n]*\)\n.*?^end[ \t]*$",source,re.M|re.S)
    assert match,name
    return match.group()
parts=[r'''
local DigitalClock={}
local Geom={new=function(self,t) return t end}
local now,dirty,queue=0,{},{}
local native_closes,actions,draws=0,{},{}
local UIManager={}
function UIManager:scheduleIn(delay,cb) queue[cb]=now+delay end
function UIManager:unschedule(cb) queue[cb]=nil end
function UIManager:setDirty(widget,mode,region) dirty[#dirty+1]={mode=mode,region=region} end
function UIManager:close() native_closes=native_closes+1 end
function DigitalClock:_cancelMagicRead() self.cancelled=true end
function DigitalClock:_cancelReturnTimer() self.timer_cancelled=true end
function DigitalClock:_resetReturnTimer() self.timer_cancelled=false end
function DigitalClock:_refreshMagicAfterInteraction() actions[#actions+1]="refresh" end
function DigitalClock:_adjustMagicBrightness(index,delta) assert(not self.magic_wizard);actions[#actions+1]=index..":"..delta end
function DigitalClock:_showMagicRegistryDialog(index) assert(not self.magic_wizard);actions[#actions+1]="registry:"..index end
function DigitalClock:_startMagicRefresh() actions[#actions+1]="start" end
function DigitalClock:_startMagicTCPScan() actions[#actions+1]="scan" end
function DigitalClock:_showMagicIPDialog() actions[#actions+1]="ip" end
function DigitalClock:onTapClose() error("background close unexpectedly dispatched") end
local Blitbuffer={COLOR_WHITE=255,COLOR_BLACK=0}
local function panelGray(level) return level*17 end
local function panelPainter(bb,x,y,w,h,cache)
    local function add(kind,...) draws[#draws+1]={kind,...} end
    return nil,nil,function(...) add("text",...) end,nil,nil,
        function(...) add("fill",...) end,function(...) add("outline",...) end
end
function DigitalClock:_paintDisplay(bb,x,y) draws[#draws+1]={"base"} end
local function make()
    now,dirty,queue,actions,draws=0,{},{},{},{}
    return setmetatable({panel_open=true,[1]=true,page=2,settings_open=false,night_active=false,
        visual_layout_key="2:false:false",dimen={x=7,y=9,w=1024,h=758},lights={{name="Cabeceira"},{name="Mesa"},{name="Parede"}}},{__index=DigitalClock})
end
local function pending() local n=0;for _ in pairs(queue) do n=n+1 end;return n end
local bb={}
function bb:invertRect(x,y,w,h) draws[#draws+1]={"invert",x,y,w,h} end
''']
parts.append(extract("magicControlLayout",True))
for name in ("_magicVisible","_refreshMagicControls","_handleMagicControlsTap","_showMagicControls","_closeMagicWizard",
             "_paintMagicControls","paintTo","_cancelPanelCleanup","_schedulePanelCleanup","_panelRedraw","onPanelSwipe","onPanelHold","onPanelTap"):
    parts.append(extract(name))
parts.append(r'''
local d=make()
d:_showMagicControls(2)
local menu=d.magic_controls
assert(d.magic_wizard==menu and menu.title=="Mesa" and #menu.buttons==4)
assert(d.cancelled and d.timer_cancelled)
assert(dirty[#dirty].mode=="flashui" and dirty[#dirty].region.w<1024)
for i,b in ipairs(menu.buttons) do
    assert(b.x>=menu.x and b.x+b.w<=menu.x+menu.w and b.y>=menu.y and b.y+b.h<=menu.y+menu.h)
    for j,c in ipairs(menu.buttons) do if i~=j then assert(b.x+b.w<=c.x or c.x+c.w<=b.x or b.y+b.h<=c.y or c.y+c.h<=b.y) end end
end
d:paintTo(bb,7,9)
assert(draws[1][1]=="base" and draws[2][1]=="fill" and draws[2][7]==255)
local day=draws
d.night_active=true;draws={};d:paintTo(bb,7,9)
assert(#draws==#day+1 and draws[#draws][1]=="invert")
for i,row in ipairs(day) do for j,v in ipairs(row) do assert(draws[i][j]==v) end end
assert(d:onPanelTap(nil,{pos={x=20,y=20}}) and #actions==0)
assert(d:onPanelSwipe(nil,{direction="west"}) and d.page==2 and d.magic_controls==menu)
assert(d:onPanelHold() and d.magic_controls==menu)
local b=menu.buttons[1]
assert(d:onPanelTap(nil,{pos={x=b.x+8+7,y=b.y+8+9}}))
assert(not d.magic_wizard and not d.magic_controls and actions[1]=="2:-10" and actions[2]=="refresh")
assert(not d.timer_cancelled and native_closes==0)
b.callback();assert(#actions==2,"stale callback executed")
d:_showMagicControls(2);menu=d.magic_controls
b=menu.buttons[2];d:_handleMagicControlsTap(b.x+1,b.y+1);assert(actions[3]=="2:10")
d:_showMagicControls(2);menu=d.magic_controls
b=menu.buttons[3];d:_handleMagicControlsTap(b.x+1,b.y+1);assert(actions[5]=="registry:2")
d:_showMagicControls();menu=d.magic_controls
b=menu.buttons[2];d:_handleMagicControlsTap(b.x+1,b.y+1);assert(actions[6]=="scan")
d:_showMagicControls(3);menu=d.magic_controls
b=menu.buttons[4];d:_handleMagicControlsTap(b.x+1,b.y+1);assert(actions[7]=="refresh" and not d.magic_wizard)
d:_showMagicControls(3);d.return_suspended=true;d:_closeMagicWizard();assert(not d.magic_controls and not d.magic_wizard)
d.magic_wizard={};d:_closeMagicWizard();assert(native_closes==1)
print("OK: menu day/night, no tap-through, exact touch mapping, stale callback blocked, native dialog unaffected")
d=make()
d.page=3;d:_panelRedraw();local first=d.visual_cleanup
assert(pending()==1 and dirty[#dirty].mode=="ui")
now=0.2;d.page=4;d:_panelRedraw();local last=d.visual_cleanup
assert(first~=last and queue[first]==nil and pending()==1 and queue[last]==1)
first();assert(d.visual_cleanup==last)
d:_panelRedraw();assert(pending()==1 and d.visual_cleanup==last)
queue[last]=nil;last();assert(not d.visual_cleanup and dirty[#dirty].mode=="full" and dirty[#dirty].region==nil)
d:_panelRedraw();assert(pending()==0 and dirty[#dirty].mode=="ui")
d.page=1;d:_panelRedraw();last=d.visual_cleanup
d:_panelRedraw(true);assert(pending()==0 and not d.visual_cleanup and dirty[#dirty].mode=="full")
local n=#dirty;last();assert(#dirty==n)
d.page=2;d:_panelRedraw();last=d.visual_cleanup
d:_cancelPanelCleanup();d.return_suspended=true
n=#dirty;last();d:_panelRedraw();assert(#dirty==n and pending()==0)
print("OK: coalesced navigation refresh, ordinary updates do not flash, force-refresh and suspend cancel pending work")
''')
assert "self:_cancelPanelCleanup()\n        self.panel_open = false" in source
assert "self:_cancelPanelCleanup()\n        self.return_suspended = true" in source
runner=next((shutil.which(s) for s in ("luajit","texlua","lua") if shutil.which(s)),None)
assert runner
with tempfile.TemporaryDirectory() as tmp:
    f=Path(tmp)/"test.lua";f.write_text("\n".join(parts))
    subprocess.run([runner,str(f)],check=True,timeout=15)

"""Actual WoL Lua packet, local-only transport, settings persistence and lifecycle."""
import re, shutil, subprocess, tempfile
from pathlib import Path
source=(Path(__file__).resolve().parents[1]/"ksd-main.lua").read_text()
def extract(name,local=False):
    prefix="local function " if local else "function DigitalClock:"
    match=re.search(r"^"+re.escape(prefix+name)+r"\([^\n]*\)\n.*?^end[ \t]*$",source,re.M|re.S)
    assert match,name
    return match.group()
start=source.index("local function wolMac")
end=source.index("-- Power only:",start)
layout=source[source.index("local SETTINGS_LAYOUT="):source.index("function DigitalClock:_redrawMagicReadings")]
parts=[r'''
local DigitalClock={}
local queue,packets,closed,dirty,storage={}, {},0,0,{}
local now=3000
local logger={warn=function() end}
local success_value=1
local fallback=false
local attempts=0
local os={time=function() return now end,date=function() return "21:30" end}
local UIManager={}
local Geom={new=function(_,t) return t end}
function UIManager:setDirty(widget,mode,region)
    assert(mode=="ui" and region.x==255 and region.y==354 and region.w==370 and region.h==52)
    dirty=dirty+1
end
function UIManager:scheduleIn(delay,cb) queue[cb]=delay end
function UIManager:unschedule(cb) queue[cb]=nil end
function UIManager:show(w) end
function UIManager:close(w) if w.onCloseWidget then w:onCloseWidget() end end
local ffiUtil={}
local route={iface="wlan0",prefix="192.168.1."}
local arp={}
local wifi=true
local fail=false
local done=false
local result="OK"
local starts,stops=0,0
function ffiUtil.runInSubProcess(cb,pipe) starts=starts+1;assert(pipe);done=false;return 123,17 end
function ffiUtil.isSubProcessDone(pid) assert(pid==123);return done end
function ffiUtil.terminateSubProcess(pid) assert(pid==123);stops=stops+1;done=true end
function ffiUtil.readAllFromFD(fd) assert(fd==17);return result end
function DigitalClock:_startReadWorker(kind,fn,limit) assert(kind=="wol");return ffiUtil.runInSubProcess(fn,true) end
function DigitalClock:_pollReadWorker(kind) assert(kind=="wol");return done,done and result or nil end
function DigitalClock:_retireReadWorker(kind) assert(kind=="wol");if not done then ffiUtil.terminateSubProcess(123) end end
local function magicSubnet() return route end
local function magicARP(r) assert(r==route);return arp end
local socket={}
function socket.udp()
    local udp={}
    function udp:setsockname(ip,port) assert(ip=="0.0.0.0" and port==0);self.bound=true;return 1 end
    function udp:settimeout(n) assert(self.bound and n==0);return 1 end
    function udp:setoption(name,value) assert(self.bound and name=="broadcast" and value==true);return 1 end
    function udp:sendto(packet,host,port)
        assert(self.bound and (host=="192.168.1.255" or host=="255.255.255.255") and port==9)
        attempts=attempts+1
        if fail or (fallback and host=="192.168.1.255") then return nil,"unreachable" end
        packets[#packets+1]=packet;return success_value
    end
    function udp:close() closed=closed+1 end
    return udp
end
local InputDialog={}
function InputDialog:new(t)
  function t:getInputText() return self.input end
  function t:onShowKeyboard() end
  return t
end
local InfoMessage={new=function(_,v) return v end}
local function require(name)
    if name=="socket" then return socket end
    if name=="ui/widget/inputdialog" then return InputDialog end
    error("unexpected module")
end
function DigitalClock:_wifiState() return wifi end
function DigitalClock:_themeSpec() return {id=self.preview.theme or "classic"} end
function DigitalClock:_panelRedraw() dirty=dirty+1 end
function DigitalClock:_resetReturnTimer() end
function DigitalClock:_cancelReturnTimer() end
function DigitalClock:_savePanelSettings(k,v) assert(k=="wol_device_v1");storage[k]=v;return not fail end
function DigitalClock:_handleMagicControlsTap() return false end
function DigitalClock:_magicVisible() return false end
function DigitalClock:_cancelMagicScan() end
function DigitalClock:_cancelMagicRefresh() end
function DigitalClock:_updateNightTheme() return false end
local function make()
    local d=setmetatable({panel_open=true,page=5,settings_open=false,dimen={w=1024,h=758},preview={wifi=true,brightness_auto=false,theme="classic"},
      persistence={readSetting=function(_,k) return storage[k] end,saveSetting=function(_,k,v) storage[k]=v end}},{__index=DigitalClock})
    d:_loadWolDevice()
    return d
end
''',extract("magicMAC",True),extract("privateMagicIP",True),source[start:end],layout,extract("onPanelTap"),extract("onPanelSwipe")]
parts.append(r'''
-- Test-only invented MAC, never a real user's identifier.
local mac="02:12:34:56:78:90"
assert(wolMac(mac)=="021234567890")
assert(not wolMac("FF:FF:FF:FF:FF:FF") and not wolMac("01:12:34:56:78:90") and not wolMac("000000000000"))
assert(not parseWolDevice(mac..", 8.8.8.8"))
assert(not parseWolDevice(mac..", 192.168.1.20; echo unsafe"))
assert(not parseWolDevice(mac..", 192.168.1.255"))
local packet=assert(wolPacket(mac))
assert(#packet==102 and packet:sub(1,6)==string.rep(string.char(255),6))
assert(packet:sub(7)==string.rep(string.char(2,18,52,86,120,144),16))
local d=make()
assert(not d.wol_device);d:_sendWol();assert(#packets==0)
d:onPanelTap(nil,{pos={x=685,y=380}})
assert(d.wol_menu_open and #packets==0)
d:onPanelTap(nil,{pos={x=500,y=305}})
assert(not d.wol_menu_open and #packets==0)
local dialog=d.wol_dialog
assert(dialog)
dialog.input=mac..", 192.168.1.63";dialog.buttons[1][3].callback()
assert(not d.wol_dialog and d.wol_device.mac=="021234567890" and storage.wol_device_v1.ip=="192.168.1.63")
d:_cancelWolMonitor();d=make();assert(d.wol_device.ip=="192.168.1.63")
d:onPanelTap(nil,{pos={x=685,y=380}})
assert(d.wol_menu_open and #packets==0)
d:onPanelTap(nil,{pos={x=898,y=200}});assert(not d.wol_menu_open and #packets==0)
d:onPanelTap(nil,{pos={x=850,y=380}})
assert(#packets==1 and packets[1]==packet and closed==1 and d.wol_status=="Inicializando")
d:_sendWol();assert(#packets==1)
now=now+3;success_value=102;d:_sendWol();assert(#packets==2)
d.page=4;now=now+3;d:_sendWol();assert(#packets==2)
d.page=5;d.settings_open=true;d:_sendWol();assert(#packets==2)
d.settings_open=false;wifi=false;d:_sendWol();assert(#packets==2)
wifi=true;route.prefix="192.168.2.";d:_sendWol();assert(#packets==2)
route.prefix="192.168.1.";fail=true;d:_sendWol();assert(#packets==2 and closed==3 and d.wol_status=="Falha UDP · Envio alternativo")
fail=false;now=now+3;fallback=true;local before=attempts;d:_sendWol();assert(attempts==before+2 and #packets==3 and closed==4 and d.wol_status=="Inicializando")
fallback=false
now=now+3;success_value=1;before=attempts;d:_sendWol();assert(attempts==before+1 and #packets==4)
print("OK: exact 102-byte packet, local broadcast only, valid MAC, explicit tap, 3s rate limit, no off-page/offline/wrong-subnet send, closed socket on error")
-- Use the same scheduled callbacks the live UI uses.
local function advanceCheck(delay)
    local cb=assert(d.wol_next);assert(queue[cb]==delay)
    queue[cb]=nil;now=now+delay;cb()
    assert(d.wol_poll and not d.wol_next)
end
local function finish(payload)
    local cb=assert(d.wol_poll);queue[cb]=nil;result=payload;done=true;cb()
    assert(not d.wol_poll)
end
advanceCheck(1)
assert(d.wol_status=="Inicializando")
finish("NO");assert(d.wol_status=="Inicializando")
advanceCheck(3)
arp["192.168.1.63"]="021234567890"
finish("OK");assert(d.wol_status=="Ligado")
d:_sendWol();assert(#packets==4)
local olddirty=dirty
advanceCheck(15);finish("OK");assert(d.wol_status=="Ligado" and dirty==olddirty)
advanceCheck(15);finish("NO");assert(d.wol_status=="Ligado")
advanceCheck(15);finish("NO");assert(d.wol_status=="Não detectado")
advanceCheck(15);finish("OK");assert(d.wol_status=="Ligado")
assert(#packets==4) -- automated status NEVER wakes
arp["192.168.1.63"]="021234567891"
d:_verifyWol();assert(d.wol_status=="IP pertence a outro dispositivo" and not d.wol_poll)
arp={};d:_verifyWol();local cb=d.wol_poll
local oldstops=stops
d:onPanelSwipe(nil,{direction="west"});assert(d.page==1 and not d.wol_poll and not d.wol_next and stops==oldstops+1)
cb();assert(not d.wol_poll)
d:onPanelSwipe(nil,{direction="east"});assert(d.page==5 and d.wol_poll)
finish("OK");assert(d.wol_status=="Não detectado") -- no matching ARP
local stale=d.wol_next
d:onPanelTap(nil,{pos={x=462,y=710}});assert(d.page==1 and not d.wol_next)
stale();assert(not d.wol_poll)
d:onPanelTap(nil,{pos={x=592,y=732}});assert(d.page==5 and d.wol_poll)
d:onPanelSwipe(nil,{direction="south"});assert(d.settings_open and not d.wol_poll and not d.wol_next)
d:onPanelSwipe(nil,{direction="north"});assert(not d.settings_open and d.wol_poll)
d:_showWolDialog();dialog=d.wol_dialog;assert(not d.wol_poll and not d.wol_next)
dialog.input=mac;dialog.buttons[1][3].callback();assert(d.wol_device.ip==nil and not d.wol_next and not d.wol_poll)
d:onPanelTap(nil,{pos={x=685,y=380}});assert(d.wol_menu_open)
d:onPanelTap(nil,{pos={x=500,y=439}});assert(not d.wol_menu_open and d.wol_status=="Cadastre um IP para verificar" and #packets==4)
d:_showWolDialog();dialog=d.wol_dialog;fail=true
dialog.buttons[1][2].callback();assert(d.wol_dialog==dialog and d.wol_device and storage.wol_device_v1.mac==d.wol_device.mac)
fail=false;dialog.buttons[1][2].callback();assert(not d.wol_device and not d.wol_dialog)
dialog.buttons[1][3].callback();assert(not d.wol_device)
assert(d:_saveWolDevice({mac=mac,ip="192.168.1.63"}))
d:_sendWol();assert(d.wol_status=="Inicializando")
now=now+61;advanceCheck(1);finish("NO");assert(d.wol_status=="Não detectado")
local pending=d.wol_next;d.return_suspended=true;d:_cancelWolMonitor()
assert(not d.wol_next and not d.wol_poll and not next(queue));pending();assert(not d.wol_poll)
print("OK: automatic status, 1/3/15s cadence, 60s boot window, two failed checks, regional refresh only on changes, ARP identity, cancellation and edit, no automatic wakes")
''')
assert "self:_cancelWolDialog();self:_cancelWolMonitor()" in source
assert "self:_cancelWolMonitor()\n        self.page, self.settings_open = 1, false" in source
assert "021234567890" not in source.upper().replace(":","").replace("-","")
runner=next(shutil.which(x) for x in ("luajit","texlua","lua") if shutil.which(x))
with tempfile.TemporaryDirectory() as tmp:
    p=Path(tmp)/"test.lua";p.write_text("\n".join(parts))
    subprocess.run([runner,str(p)],check=True,timeout=15)

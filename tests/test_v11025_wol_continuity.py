"""Real WoL functions, simulated sockets, route/ARP and ICMP worker; no network traffic."""
import re, shutil, subprocess, tempfile
from pathlib import Path
src=(Path(__file__).resolve().parents[1]/"ksd-main.lua").read_text()
def fn(name,local=False):
    m=re.search(r"^"+re.escape(("local function " if local else "function DigitalClock:")+name)+r"\([^\n]*\)\n.*?^end[ \t]*$",src,re.M|re.S)
    assert m,name
    return m.group()
parts=[r'''
local DigitalClock,UIManager,logger,Geom={},{},{warn=function()end},{new=function(_,x)return x end}
local now,route,arp,wifi,queue,attempts,packets,closed,starts,stops,done,result,setup_change,poll_change,fail_primary,stale_arp,after_send
local os={time=function()return now end,date=function()return "12:00" end}
function UIManager:scheduleIn(delay,cb)assert(not queue[cb]);queue[cb]=delay end
function UIManager:unschedule(cb)queue[cb]=nil end
function UIManager:setDirty()end
function DigitalClock:_wifiState()return wifi end
-- Return a snapshot, as the real kernel route parser does.
local function magicSubnet()return route and {iface=route.iface,prefix=route.prefix} end
local function magicARP(r)if stale_arp or (route and r.iface==route.iface and r.prefix==route.prefix) then return arp end;return {} end
function DigitalClock:_startReadWorker(kind,fn,limit)assert(kind=="wol" and limit==8);starts=starts+1;done=false;return 123,17 end
function DigitalClock:_retireReadWorker(kind)assert(kind=="wol");stops=stops+1 end
function DigitalClock:_pollReadWorker(kind)
    assert(kind=="wol")
    if poll_change then route=poll_change;poll_change=nil end
    return done,done and result or nil
end
local socket={}
function socket.udp()
    local u={}
    function u:setsockname()return 1 end
    function u:settimeout(n)assert(n==0);return 1 end
    function u:setoption(k,v)
        assert(k=="broadcast" and v)
        if setup_change then route=setup_change;setup_change=nil end
        return 1
    end
    function u:sendto(packet,host,port)
        attempts=attempts+1;assert(#packet==102 and port==9)
        if fail_primary and host~="255.255.255.255" then route=fail_primary;return nil,"unreachable" end
        packets[#packets+1]=host;if after_send then route=after_send end;return #packet
    end
    function u:close()closed=closed+1 end
    return u
end
local function require(name)assert(name=="socket");return socket end
''',fn("magicMAC",True),fn("privateMagicIP",True),src[src.index("local function wolMac"):src.index("-- Power only:",src.index("local function wolMac"))],
r'''
local mac="021234567890"
local ip="192.168.1.63"
local function new()
    now=3000;route={iface="wlan0",prefix="192.168.1."};arp={[ip]=mac};wifi=true
    queue={};attempts=0;packets={};closed=0;starts=0;stops=0;done=false;result=nil
    setup_change=nil;poll_change=nil;fail_primary=nil;stale_arp=false;after_send=nil
    return setmetatable({panel_open=true,page=5,settings_open=false,preview={wifi=true,theme="classic"},dimen={w=1024,h=758},wol_device={mac=mac,ip=ip}}, {__index=DigitalClock})
end
local function check(d,delay)
    local cb=assert(d.wol_next);assert(queue[cb]==delay);queue[cb]=nil;now=now+delay;cb();assert(d.wol_poll)
end
local function finish(d,payload)
    local cb=assert(d.wol_poll);queue[cb]=nil;done=true;result=payload;cb();assert(not d.wol_poll)
end
local function online(d)
    d:_verifyWol();finish(d,"OK");assert(d.wol_status=="Ligado" and #packets==0)
end
local function count()local n=0;for _ in pairs(queue)do n=n+1 end;return n end
local errors=0
local function test(label,f)
    local ok,err=pcall(f)
    if ok then print("OK "..label)else errors=errors+1;print("FAIL "..label..": "..tostring(err))end
end
test("route changed during socket setup; no primary broadcast",function()
    local d=new();setup_change={iface="wlan1",prefix="192.168.1."}
    d:_sendWol();assert(attempts==0 and #packets==0 and closed==1 and d.wol_next and count()==1)
end)
test("same prefix on different interface cannot suppress explicit wake with old confirmation",function()
    local d=new();online(d)
    route={iface="wlan1",prefix="192.168.1."};arp={}
    d:_sendWol();assert(#packets==1 and closed==1 and d.wol_status=="Inicializando" and count()==1)
end)
test("old connected state and boot window are not applied to another route",function()
    local d=new();online(d)
    route={iface="wlan1",prefix="192.168.1."};arp={}
    check(d,15);assert(d.wol_status~="Ligado")
    finish(d,"NO");assert(d.wol_status=="Não detectado")
    d:_sendWol();assert(d.wol_status=="Inicializando" and #packets==1)
    route={iface="wlan2",prefix="192.168.1."}
    check(d,1);finish(d,"NO");assert(d.wol_status=="Não detectado" and #packets==1)
end)
test("route change while consuming worker result rejects old success",function()
    local d=new();d:_verifyWol()
    poll_change={iface="wlan1",prefix="192.168.1."};stale_arp=true
    finish(d,"OK");assert(d.wol_status~="Ligado" and not d.wol_confirmed_at and d.wol_next and count()==1)
end)
test("fresh confirmation must still match current neighbor",function()
    local d=new();online(d);arp[ip]="021234567891"
    d:_sendWol();assert(#packets==1 and d.wol_status=="Inicializando")
    -- Address is optional, wake packet targets the registered MAC, not this other IP.
    local cb=assert(d.wol_next);queue[cb]=nil;now=now+1;cb()
    assert(d.wol_status=="IP pertence a outro dispositivo" and not d.wol_poll and d.wol_next and #packets==1)
end)
test("Wi-Fi loss invalidates cached confirmation; reconnect never wakes automatically",function()
    local d=new();online(d);wifi=false
    d:_sendWol();assert(#packets==0 and not d.wol_confirmed_at and d.wol_status~="Ligado" and d.wol_next)
    wifi=true;check(d,15);finish(d,"OK");assert(d.wol_status=="Ligado" and #packets==0)
end)
test("successful send followed by route change is not replayed or credited to new route",function()
    local d=new();after_send={iface="wlan1",prefix="192.168.1."}
    d:_sendWol();assert(attempts==1 and #packets==1 and not d.wol_boot_start and d.wol_status~="Inicializando")
    check(d,15);finish(d,"NO");assert(#packets==1 and d.wol_status=="Não detectado")
end)
test("existing fallback cannot continue after route changes; no repeated writes",function()
    local d=new();fail_primary={iface="wlan1",prefix="192.168.1."}
    d:_sendWol();assert(attempts==1 and #packets==0 and closed==1)
end)
test("normal confirmation, repeated tap throttling, and canceled callback",function()
    local d=new();online(d);d:_sendWol();assert(#packets==0)
    now=now+16;d:_sendWol();assert(#packets==1);d:_sendWol();assert(#packets==1)
    check(d,1);local stale=d.wol_poll;d.page=1;d:_cancelWolMonitor();assert(count()==0)
    stale();assert(not d.wol_poll and #packets==1 and count()==0 and stops==1)
end)
assert(errors==0,errors.." WoL continuity regression(s)")
''']
runner=next(shutil.which(x) for x in ("luajit","texlua","lua") if shutil.which(x))
with tempfile.TemporaryDirectory() as tmp:
    p=Path(tmp)/"wol.lua";p.write_text("\n".join(parts));subprocess.run([runner,str(p)],check=True,timeout=15)

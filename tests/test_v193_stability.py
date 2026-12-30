"""KSD V1.9.3 regression models: actual Lua against deterministic fake kernel/UI.
No network, shell commands or real devices are used."""
from pathlib import Path
import re, shutil, subprocess, tempfile
src=(Path(__file__).resolve().parents[1]/"ksd-main.lua").read_text()
def fn(name,local=False):
    prefix="local function " if local else "function DigitalClock:"
    m=re.search(r"^"+re.escape(prefix+name)+r"\([^\n]*\)\n.*?^end[ \t]*$",src,re.M|re.S)
    assert m,name
    return m.group()
assert "isSubProcessDone(" not in src and "readAllFromFD(" not in src
assert 'inside(870,704,121,50)' in src
assert 'curl -q --noproxy' in src and '--proto \'=https\'' in src
assert 'ssl.https' not in src and '--insecure' not in src
hour_select=src[src.index('        local hours={};local now=os.date'):src.index('        if #hours==0 then')]
parts=[r'''
local DigitalClock={}
local real_os=os
local now=real_os.time{year=2026,month=12,day=19,hour=22,min=0,sec=0}
local os={time=function(t) if t then return real_os.time(t) end;return now end,
    date=function(fmt,stamp) return real_os.date(fmt,stamp or now) end}
local queue={}
local UIManager={scheduleIn=function(_,delay,callback) queue[callback]=delay end}
local errno,alive,closed,killed=0,true,0,0
local readqueue={}
local C={F_GETFL=3,F_SETFL=4,O_NONBLOCK=2048,WNOHANG=1}
local ffi={C=C}
function ffi.new() return {} end
function ffi.cast(_,value) return value end
function ffi.errno() return errno end
function ffi.string(buf,n) return (buf.value or ""):sub(1,n) end
function C.fcntl(fd,op,flags) assert(fd==17);return 0 end
function C.waitpid(pid,st,flags)
    assert(pid==123 and flags==1,"blocking wait forbidden")
    if alive then return 0 end
    st[0]=0;return pid
end
function C.read(fd,buf,n)
    assert(fd==17 and n==4096)
    local value=table.remove(readqueue,1)
    if value==nil then errno=11;return -1 end
    if value=="EOF" then return 0 end
    buf.value=value;return #value
end
function C.close(fd) assert(fd==17);closed=closed+1;return 0 end
function C.kill(pid,sig) assert((pid==123 or pid==-123) and sig==9);killed=killed+1;return 0 end
local ffiUtil={runInSubProcess=function(cb,pipe) assert(pipe);return 123,17 end}
local native_require=require
local function require(name)
    if name=="ffi" then return ffi end
    if name=="bit" then return {bor=function(a,b)return a+b end} end
    if name=="ffi/posix" then return {} end
    return native_require(name)
end
''',fn("_startReadWorker"),fn("_retireReadWorker"),fn("_pollReadWorker"),fn("_parseForecast"),fn("_alertsStale"),fn("_alertStatus"),r'''
local d=setmetatable({preview={alerts=true,wifi=true},_activeAlerts=function() return {} end,_wifiConnected=function() return true end},{__index=DigitalClock})
-- Read before exit and handle fragmented frames, EAGAIN, EOF and bounded completion.
assert(d:_startReadWorker("weather",function()return "hello"end,65536))
readqueue={"5:he"}
local complete,payload=d:_pollReadWorker("weather");assert(not complete and not payload and closed==0)
readqueue={"llo","EOF"}
complete,payload=d:_pollReadWorker("weather");assert(not complete and closed==0)
alive=false
complete,payload=d:_pollReadWorker("weather");assert(complete and payload=="hello" and closed==1 and not d.read_workers.weather)
-- Incomplete frame is never accepted even if exit status is successful.
alive=false;readqueue={"9:short","EOF"}
assert(d:_startReadWorker("alerts",function()end,8192))
complete,payload=d:_pollReadWorker("alerts");assert(complete and payload==nil and closed==2)
-- Cancel promptly, close exactly once, no duplicate worker, reap on scheduled callback.
alive=true
assert(d:_startReadWorker("wol",function()end,8))
d:_retireReadWorker("wol")
assert(closed==3 and killed==2 and d.read_workers.wol.retired)
assert(not d:_startReadWorker("wol",function()end,8))
d:_retireReadWorker("wol");assert(closed==3 and killed==2)
alive=false;local cb=assert(next(queue));queue[cb]=nil;cb();assert(not d.read_workers.wol)
-- Overflow also retires instead of blocking.
alive=true;readqueue={string.rep("a",25)}
assert(d:_startReadWorker("wol",function()end,8))
complete,payload=d:_pollReadWorker("wol");assert(complete and not payload and killed==4)
alive=false;cb=assert(next(queue));queue[cb]=nil;cb()
print("OK: framed data, EAGAIN, EOF, truncated/oversize rejection, nonblocking cancellation and one retired worker")
-- Complete producer-shaped fixture; retain malformed/duplicate/old-date checks.
local lines={"3\tNublado","C|22|3|16|30|23|78|12|360|1"}
for i=0,47 do
    local at=real_os.time{year=2026,month=12,day=19+math.floor(i/24),hour=i%24,min=0,sec=0}
    lines[#lines+1]="H|"..real_os.date("%Y-%m-%dT%H:00",at).."|22|3|0"
end
for i=0,6 do
    local at=real_os.time{year=2026,month=12,day=19+i,hour=12}
    lines[#lines+1]="D|"..real_os.date("%Y-%m-%d",at).."|16|30|3|100"
end
local good=table.concat(lines,"\n")
assert(d:_parseForecast(good,now))
local f=d.forecast
assert(not d:_parseForecast(good:gsub("78","999"),now) and d.forecast==f)
assert(not d:_parseForecast("3\tNublado\nC|22|3|16|30|23|78|12|360|1",now))
assert(not d:_parseForecast(good:gsub("T23:00","T22:00"),now))
assert(not d:_parseForecast(good:gsub("D|2026%-12%-19","D|2026-12-18"),now))
''','do',hour_select,r'''
assert(#hours==2 and hours[2][2]=="2026-12-19T23:00")
end
d.alert_stamp=now-3601
assert(d:_alertStatus()=="Sem verificação")
d.alert_stamp=now-10;assert(d:_alertStatus():match("Sem avisos"))
d._activeAlerts=function()return {{1,2}} end
d.alert_stamp=now-3601;assert(d:_alertStatus()=="Aviso anterior")
d.alert_stamp=now-10;assert(d:_alertStatus()=="Aviso vigente")
print("OK: previous good forecast preserved, invalid weather/duplicates rejected, no next day in daily view, alerts expire")
''']
runner=next(shutil.which(x) for x in ("luajit","texlua","lua") if shutil.which(x))
with tempfile.TemporaryDirectory() as tmp:
    p=Path(tmp)/"test.lua";p.write_text("\n".join(parts))
    subprocess.run([runner,str(p)],check=True,timeout=15)

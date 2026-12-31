"""Actual climate parser and weather/alert scheduling with synthetic Sao Paulo data.
No Internet, hardware, live forecast, or actual subprocess side effects.
"""
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

src = (Path(__file__).resolve().parents[1] / "ksd-main.lua").read_text()
def fn(name, local=False):
    prefix = "local function " if local else "function DigitalClock:"
    m = re.search(r"^"+re.escape(prefix+name)+r"\([^\n]*\)\n.*?^end[ \t]*$", src, re.S|re.M)
    assert m, name
    return m.group()

pre = r'''
local DigitalClock,UIManager={},{}
local WEATHER_RETRY,WEATHER_CITY=300,"São Paulo"
local now=os.time{year=2026,month=12,day=31,hour=23,min=59,sec=0}
local real_time,real_date=os.time,os.date
-- Use one simulated civil time for both os.time and implicit os.date.
local os=setmetatable({time=function(t) if t then return real_time(t) end;return now end,
    date=function(fmt,t) return real_date(fmt,t or now) end},{__index=os})
local queue={}
function UIManager:scheduleIn(delay,cb) assert(not queue[cb],"duplicate callback");queue[cb]=delay end
function UIManager:unschedule(cb) if cb then queue[cb]=nil end end
function UIManager:setDirty() end
local fetchWeather,fetchAlerts=function() end,function() end
function DigitalClock:_wifiState() return self.radio end
function DigitalClock:_wifiConnected() return self.online end
function DigitalClock:_themeSpec() return {id="classic"} end
function DigitalClock:_panelRedraw() end
function DigitalClock:_dirtyDailyWeatherControl() end
function DigitalClock:_syncAutoLight() self.light_updates=(self.light_updates or 0)+1 end
function DigitalClock:_savePanelSettings(key,value) self.saved=value;return true end
function DigitalClock:_startReadWorker(kind,fn,limit)
    assert(not self.workers[kind],"overlapping worker: "..kind)
    self.workers[kind]=true;self.starts[kind]=(self.starts[kind] or 0)+1
    return 42,10
end
function DigitalClock:_pollReadWorker(kind)
    assert(self.workers[kind]);self.workers[kind]=nil
    return true,self.responses[kind]
end
function DigitalClock:_retireReadWorker(kind)
    assert(self.workers[kind]);self.workers[kind]=nil
    self.retired[kind]=(self.retired[kind] or 0)+1
end
local function make()
    queue={}
    return setmetatable({panel_open=true,refresh_session={},page=3,radio=true,online=true,
       preview={wifi=true,alerts=true,interval=30,eco=true},responses={},workers={},starts={},retired={}},{__index=DigitalClock})
end
local function run(cb)
    assert(queue[cb],"callback absent");queue[cb]=nil;cb()
end
local function payload(stamp)
    local t=os.date("*t",stamp)
    local lines={"3\tNublado","C|22|3|16|30|23|78|12|360|1"}
    for i=0,47 do
        local at=real_time{year=t.year,month=t.month,day=t.day+math.floor(i/24),hour=i%24,min=0,sec=0}
        lines[#lines+1]="H|"..os.date("%Y-%m-%dT%H:00",at).."|22|3|0"
    end
    for i=0,6 do
        local at=real_time{year=t.year,month=t.month,day=t.day+i,hour=12}
        lines[#lines+1]="D|"..os.date("%Y-%m-%d",at).."|16|30|3|100"
    end
    return table.concat(lines,"\n")
end
'''
parts=[pre,fn("_parseForecast"),r'''
local d=make()
local good=payload(now)
assert(d:_parseForecast(good,now),"complete year boundary")
local f,stamp=d.forecast,d.forecast_stamp
local function reject(p,why)
    assert(not d:_parseForecast(p,now),"accepted "..why)
    assert(d.forecast==f and d.forecast_stamp==stamp,"last good forecast lost")
end
reject(good:gsub("\nD|2027%-01%-04[^\n]*",""),"missing daily record")
reject(good:gsub("\nH|2027%-01%-01T15:00[^\n]*",""),"missing hourly record")
reject(good:gsub("T15:00","T15:30",1),"non-hour boundary")
reject(good:gsub("D|2027%-01%-06","D|2027-01-07"),"gap in final day")
reject(good:gsub("H|2026%-12%-31T00:00","H|2026-12-30T23:00",1),"incorrect start hour/day")
reject(good:gsub("D|2026%-12%-31|16|30","D|2026-12-31|17|30"),"inconsistent current/daily extrema")
assert(d:_parseForecast(good:gsub("|22|3|0","|?|?|?",1),now),"optional unknown values rejected")
now=real_time{year=2028,month=2,day=28,hour=23,min=59}
assert(d:_parseForecast(payload(now),now),"leap-year boundary")
now=real_time{year=2026,month=12,day=31,hour=23,min=59}
print("OK: complete 48 hourly and 7 daily calendar slots, gaps, extrema, optional values, year/leap boundaries")
''']
names=("_setWeatherText","_cancelWeather","_weatherInterval","_queueWeather","_weatherDelay","_markWeatherOffline",
       "_restoreWeatherCache","_setupWeather","_cancelAlerts","_queueAlerts","_setupAlerts","_weatherPresentationStale",
       "_syncClimateContinuity")
parts.extend(fn(n) for n in names if n!="_setupAlerts" and (n!="_syncClimateContinuity" or "function DigitalClock:_syncClimateContinuity" in src))
parts.extend([fn("decodeAlertPayload",True),fn("_setupAlerts"),r'''
d=make();d:_setupWeather();d:_setupAlerts()
d:_syncClimateContinuity(now)
d.responses.weather=payload(now);run(d.autoRefreshWeather);run(d.pollWeather)
d.responses.alerts="OK\t0";run(d.refreshAlerts);run(d.pollAlerts)
assert(d.saved and d.forecast_stamp==now and d.alert_stamp==now)
assert(not d:_weatherPresentationStale(now,true))
assert(queue[d.autoRefreshWeather]==1800 and queue[d.refreshAlerts]==1800)
-- A dropped connection invalidates previous data, cancels current jobs, and does
-- not reset retries on subsequent offline minute ticks.
run(d.autoRefreshWeather);run(d.refreshAlerts)
d.online=false;d:_syncClimateContinuity(now)
assert(not d.weather_pid and not d.alert_pid and d.retired.weather==1 and d.retired.alerts==1)
assert(d.alert_failed and d.visual_weather_text:find("(ant.)",1,true))
local queued=queue[d.autoRefreshWeather];assert(queued)
d:_syncClimateContinuity(now);assert(queue[d.autoRefreshWeather]==queued and d.retired.weather==1)
-- Return of Wi-Fi requests one fresh read per enabled service even in eco mode.
d.online=true;d:_syncClimateContinuity(now)
assert(queue[d.autoRefreshWeather]<=2 and queue[d.refreshAlerts]<=2)
assert(d:_weatherPresentationStale(now,true),"stale cache advertised as fresh")
run(d.autoRefreshWeather);run(d.refreshAlerts)
d:_syncClimateContinuity(now)
assert(d.workers.weather and d.workers.alerts and not queue[d.autoRefreshWeather] and not queue[d.refreshAlerts])
run(d.pollWeather);run(d.pollAlerts)
assert(not d:_weatherPresentationStale(now,true) and not d.alert_failed)
-- Failed refresh preserves the actual prior model/cache and old indication.
local old,cache=d.forecast,d.saved
run(d.autoRefreshWeather);d.responses.weather="3\tNublado\nC|22|3|16|30|23|78|12|360|1"
run(d.pollWeather);assert(d.forecast==old and d.saved==cache and d:_weatherPresentationStale(now,true))
-- Midnight with valid but previous-date data schedules new climate, even in eco.
d.responses.weather=payload(now);run(d.autoRefreshWeather);run(d.pollWeather)
now=now+60
assert(d:_weatherPresentationStale(now,true) and d:_weatherDelay()==1)
d:_syncClimateContinuity(now)
assert(queue[d.autoRefreshWeather]<=2)
d.responses.weather=payload(now);run(d.autoRefreshWeather);run(d.pollWeather)
assert(not d:_weatherPresentationStale(now,true) and #d.forecast.daily==7)
-- Lost link during in-flight results: don't commit after disconnect, even before
-- the minute monitor runs. No user preference or alert enable flag is changed.
run(d.autoRefreshWeather);run(d.refreshAlerts)
d.online=false;old,cache=d.forecast,d.saved
run(d.pollWeather);run(d.pollAlerts)
assert(d.forecast==old and d.saved==cache and d.alert_failed)
assert(d.retired.weather==2 and d.retired.alerts==2)
-- A connection state that can't be read must not masquerade as a reconnection.
d:_syncClimateContinuity(now);d.online=nil
local wait=queue[d.autoRefreshWeather];d:_syncClimateContinuity(now);assert(queue[d.autoRefreshWeather]==wait)
-- Do not turn on Wi-Fi or run weather/alert requests when explicitly disabled.
d.preview.wifi=false;d:_syncClimateContinuity(now)
assert(not queue[d.autoRefreshWeather] and not queue[d.refreshAlerts])
d.online=true;d:_syncClimateContinuity(now)
assert(not queue[d.autoRefreshWeather] and not queue[d.refreshAlerts])
-- Existing suspension/closure ownership rejects stale callbacks.
local w,a=d.autoRefreshWeather,d.refreshAlerts
d.return_suspended=true;d:_cancelWeather();d:_cancelAlerts()
w();a();d:_syncClimateContinuity(now);assert(next(queue)==nil)
print("OK: offline cancellation, reconnect, no duplicate reads, failed forecast cache, midnight/eco, disabled/unknown link, suspend")
'''])
runner=next(shutil.which(x) for x in ("luajit","texlua","lua") if shutil.which(x))
with tempfile.TemporaryDirectory() as tmp:
    p=Path(tmp)/"climate.lua";p.write_text("\n".join(parts))
    subprocess.run([runner,str(p)],check=True,timeout=15)
assert "self:_syncClimateContinuity(os.time())" in src

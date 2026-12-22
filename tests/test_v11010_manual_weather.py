"""Execute the actual manual and automatic weather wrappers with a simulated worker."""
from pathlib import Path
import re, subprocess, shutil, tempfile
src=(Path(__file__).resolve().parents[1]/"ksd-main.lua").read_text()
def fn(name):
    return re.search(r"^function DigitalClock:"+re.escape(name)+r"\([^\n]*\)\n.*?^end[ \t]*$",src,re.S|re.M).group()
pre=r'''
local DigitalClock={}
local UIManager={}
local Geom={new=function(_,v)return v end}
local queue,dirty={},{}
function UIManager:scheduleIn(n,cb) assert(not queue[cb],"duplicate queued callback");queue[cb]=n end
function UIManager:unschedule(cb)queue[cb]=nil end
function UIManager:setDirty(_,mode,region) dirty[#dirty+1]={mode=mode,region=region} end
local WEATHER_CITY="São Paulo"
local WEATHER_RETRY=300
local fetchWeather=function()end
function DigitalClock:_themeSpec() return {id=self.preview.theme} end
function DigitalClock:_restoreWeatherCache()self.forecast_stamp=123;self.forecast={cached=true} end
function DigitalClock:_wifiState()return self.radio end
function DigitalClock:_wifiConnected()return self.online end
function DigitalClock:_startReadWorker(kind,call,limit)
    assert(kind=="weather" and call==fetchWeather and limit==65536)
    assert(not self.worker,"overlapping worker")
    self.attempts=(self.attempts or 0)+1
    if self.failstart then return false end
    self.worker=true;return 42,10
end
function DigitalClock:_pollReadWorker(kind)
    assert(kind=="weather" and self.worker)
    if self.inflight then return false end
    self.worker=false
    return true,self.payload
end
function DigitalClock:_retireReadWorker(kind) assert(kind=="weather");self.worker=false;self.retired=(self.retired or 0)+1 end
function DigitalClock:_parseForecast(payload)
    if payload:find("INVALID",1,true) then return false end
    self.forecast={new=true};self.forecast_stamp=456;return true
end
function DigitalClock:_syncAutoLight()self.synced=(self.synced or 0)+1 end
function DigitalClock:_savePanelSettings(k,v) assert(k=="weather_cache" and v.stamp==456);self.saved=v end
local DAILY_WEATHER_LAYOUT={refresh={x=815,y=682,w=55,h=56},footer={x=870,y=690,w=127,h=40}}
'''
parts=[pre]+[fn(n) for n in ("_setWeatherText","_cancelWeather","_weatherInterval","_queueWeather","_weatherDelay","_markWeatherOffline","_refreshWeatherNow","_setupWeather","_dirtyTimedRegion","_dirtyDailyWeatherControl")]+[r'''
local function check(d)
    assert(queue[d.autoRefreshWeather]==nil and queue[d.pollWeather]==1 and d.weather_pid==42 and d.worker)
end
local function run(cb)
    assert(queue[cb]);queue[cb]=nil;cb()
end
local d=setmetatable({panel_open=true,refresh_session=1,page=3,preview={wifi=true,interval=30,theme="classic",eco=false},
    dimen={w=1024,h=758,x=7,y=9},online=true,radio=true}, {__index=DigitalClock})
d:_setupWeather()
assert(queue[d.autoRefreshWeather]==1)
local old=d.forecast
assert(d:_refreshWeatherNow());check(d)
assert(d.attempts==1 and d.forecast==old and #dirty==2)
assert(dirty[1].region.x==820 and dirty[1].region.y==689 and dirty[1].region.w==59)
for i=1,4 do assert(not d:_refreshWeatherNow()) end
assert(d.attempts==1 and d.forecast==old);check(d)
-- Success uses the existing cache/persistence and schedules the normal interval.
d.payload="2\tSão Paulo | 27°"
run(d.pollWeather)
assert(d.forecast.new and d.forecast_stamp==456 and d.saved.stamp==456 and d.synced==1)
assert(queue[d.autoRefreshWeather]==1800 and not d.weather_pid and not d.worker and not d.weather_refresh_error)
-- Offline manual tap preserves the preexisting auto schedule and existing forecast.
d.online=false
old=d.forecast
assert(not d:_refreshWeatherNow());assert(d.attempts==1 and queue[d.autoRefreshWeather]==1800 and d.forecast==old and d.weather_refresh_error=="Sem conexão Wi-Fi")
d.online=true;d.preview.interval=15
assert(d:_refreshWeatherNow());check(d)
d.payload="2\tINVALID"
run(d.pollWeather)
assert(d.forecast==old and d.weather_refresh_error=="Falha na consulta" and queue[d.autoRefreshWeather]==300)
-- Auto remains functional and is not duplicated by a tap during its worker.
d.payload="2\tSão Paulo | 27°"
run(d.autoRefreshWeather);check(d);assert(not d:_refreshWeatherNow())
run(d.pollWeather);assert(queue[d.autoRefreshWeather]==900 and not d.weather_refresh_error)
-- Timeout cleans up the worker and resumes the existing retry policy.
assert(d:_refreshWeatherNow());d.inflight=true;d.weather_polls=20
run(d.pollWeather);assert(not d.worker and not d.weather_pid and d.retired==1 and queue[d.autoRefreshWeather]==300)
d.inflight=false
-- Disabled Wi-Fi: never starts a manual request or silently turns on Wi-Fi.
d.preview.wifi=false;d:_cancelWeather();local attempts=d.attempts
assert(not d:_refreshWeatherNow() and d.attempts==attempts and not queue[d.autoRefreshWeather])
d.preview.wifi=true;d.preview.theme="editorial";assert(not d:_refreshWeatherNow())
d.preview.theme="classic";d.return_suspended=true;assert(not d:_refreshWeatherNow())
d.return_suspended=false;d.page=5;assert(not d:_refreshWeatherNow())
-- Weekly Classic uses the same worker and automatic schedule.
d.page=4;local n=d.attempts;d.payload="2\tSão Paulo | 27°"
assert(d:_refreshWeatherNow());check(d);assert(d.attempts==n+1 and not d:_refreshWeatherNow())
run(d.pollWeather);assert(queue[d.autoRefreshWeather]==900 and not d.weather_pid and not d.weather_refresh_error)
d.page=3;d.settings_open=true;assert(not d:_refreshWeatherNow());d.settings_open=false
-- Started worker is canceled on suspend/close, no timer leaks.
assert(d:_refreshWeatherNow());d.return_suspended=true;d:_cancelWeather()
assert(not d.weather_pid and not d.worker and next(queue)==nil and d.retired==2)
-- Failed worker start does not discard data and leaves automatic retry scheduled.
d.return_suspended=false;d.failstart=true;d.preview.eco=true
assert(d:_refreshWeatherNow());assert(not d.weather_pid and not d.worker and queue[d.autoRefreshWeather]==900)
assert(d.weather_refresh_error=="Falha na consulta")
print("OK: manual/auto, no duplicate, offline, invalid data, cancel/timeout, interval, failed start, eco mode")
''']
runner=next(shutil.which(x) for x in ("luajit","texlua","lua") if shutil.which(x))
with tempfile.TemporaryDirectory() as t:
    p=Path(t)/"manual.lua";p.write_text("\n".join(parts));subprocess.run([runner,str(p)],check=True,timeout=15)

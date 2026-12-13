-- Executa as funcoes reais do candidato em LuaJIT, sem KOReader nem rede.
local function read(path)
    local f=assert(io.open(path,"rb")); local s=f:read("*a"); f:close(); return s
end
local base=read("ksd-main.lua")
local candidate=read("experiments/5a/ksd-main.lua")
local function extract(s,a,b)
    local i=assert(s:find(a,1,true)); local j=assert(s:find(b,i+#a,true))
    return s:sub(i,j-1)
end
local function solar(s)
    local env={DigitalClock={}, WEATHER_LAT="-23.55", WEATHER_LON="-46.63", calls=0}
    setmetatable(env,{__index=_G})
    local code=extract(s,"local function solarMinutes(now)","local function defaultPreferences()")
    code=code:gsub("local function solarMinutes%(now%)","local function solarMinutes(now)\n calls=calls+1",1)
    local f=assert(loadstring(code)); setfenv(f,env); f()
    local clock=setmetatable({preview={night_mode="auto"}},{__index=env.DigitalClock})
    return clock,env
end
local old,oe=solar(base)
local new,ne=solar(candidate)
local n=0
for _,day in ipairs({{2026,347},{2026,348},{2024,60},{2027,1},{2026,347}}) do
    for _,mode in ipairs({"auto","day","night","auto"}) do
        old.preview.night_mode=mode; new.preview.night_mode=mode
        for minute=0,1439 do
            local t={year=day[1],yday=day[2],hour=math.floor(minute/60),min=minute%60}
            assert(old:_updateNightTheme(t)==new:_updateNightTheme(t),"changed flag")
            assert(old.night_active==new.night_active,"theme")
            assert(old.solar_rise==new.solar_rise and old.solar_set==new.solar_set,"solar bounds")
            n=n+1
        end
    end
end
assert(oe.calls==n and ne.calls==5,"cache call count")
print("OK solar: "..n.." identical evaluations; formula calls "..oe.calls.." -> "..ne.calls)
local function weather(kind)
    local count,reset,decodes=0,0,0
    local https={request=function(req)
        if kind=="exception" then error("transport") end
        if kind=="http_error" then return 1,503 end
        if kind=="transport" then return nil,"closed" end
        if kind=="sink_error" then req.sink(nil,"closed"); return 1,200 end
        local length=kind=="oversize" and 256*1024+1 or kind=="limit" and 256*1024 or 3
        while length>0 do
            local len=math.min(length,4096)
            local ok=req.sink(string.rep("x",len))
            length=length-len
            if not ok then return nil,"sink rejected" end
        end
        if kind=="ignored_sink" then req.sink(string.rep("x",256*1024)); return 1,200 end
        return 1,200
    end}
    local socketutil={set_timeout=function() count=count+1 end,reset_timeout=function() reset=reset+1 end}
    -- KOReader JSON.decode is a callable object exposing decode.simple.
    local simple={}
    local json={decode=setmetatable({simple=simple},{__call=function(_, body, mode)
        assert(type(body)=="string" and mode==simple,"JSON decoder contract")
        decodes=decodes+1
        return {current={temperature_2m=25,weather_code=0},daily={temperature_2m_min={20},temperature_2m_max={30}}}
    end})}
    local env={WEATHER_URL="test",WEATHER_CITY="Sao Paulo",weatherDescription=function()return "clear"end,
        require=function(name) return assert(({["ssl.https"]=https,socketutil=socketutil,json=json})[name],name) end}
    setmetatable(env,{__index=_G})
    local code=extract(candidate,"local function fetchWeather()","-- INMET experimental").."\nreturn fetchWeather"
    local f=assert(loadstring(code));setfenv(f,env);local result=f()()
    assert(count==1 and reset==1,"timeout restoration "..kind)
    if kind=="ok" or kind=="limit" then
        assert(type(result)=="string" and decodes==1,kind)
    else
        assert(result==nil and decodes==0,kind)
    end
    print("OK weather: "..kind)
end
for _,k in ipairs({"ok","limit","oversize","ignored_sink","sink_error","transport","exception","http_error"}) do weather(k) end
assert(candidate:find("self:_weatherInterval()+WEATHER_RETRY",1,true),"freshness policy")
print("OK freshness threshold uses configured interval")

-- Full 24-hour cycle, including midnight, repeated callbacks and clock jumps.
local env={DigitalClock={}}
setmetatable(env,{__index=_G})
local code=extract(candidate,"function DigitalClock:_updateClockDigits(time_string)","function DigitalClock:setupAutoRefreshTime()")
local fn=assert(loadstring(code));setfenv(fn,env);fn()
local actual={}
local clock=setmetatable({time_digit_widgets={},last_digit_time="0000"},{__index=env.DigitalClock})
local calls=0
for i=1,4 do
    local index=i
    actual[index]="0"
    clock.time_digit_widgets[index]={setText=function(_,digit) calls=calls+1;actual[index]=digit end}
end
local function check(value, expected)
    local before=calls
    local count=clock:_updateClockDigits(value)
    assert(count==expected and calls-before==expected,"digit count "..value)
    assert(table.concat(actual)==value,"digit contents "..value)
end
for minute=1,1440 do
    local m=minute%1440
    local value=string.format("%02d%02d",math.floor(m/60),m%60)
    local expected=0
    for i=1,4 do
        if clock.last_digit_time:sub(i,i)~=value:sub(i,i) then expected=expected+1 end
    end
    check(value,expected)
end
assert(calls==1611,"full-day call count")
print("OK digits: 1440 minute transitions, including midnight; setText 5760 -> "..calls)
check("0000",0)
check("2359",4)
check("1200",4)
check("1200",0)
check("1159",3)
clock.last_digit_time=nil
check("1159",4)
assert(candidate:find("self.last_digit_time = time_string -- widgets have just been created",1,true),"cache initialization")
assert(candidate:find("self:_updateClockDigits(time_string)",1,true),"callback integration")
print("OK digits: repeated callback, clock jumps, missing cache and initialization")

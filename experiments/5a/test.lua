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

-- Compare complete drawing command traces with the original painter geometry.
-- The surrounding page layout is identical in both runs; widgets are stubs.
local function paint(source, page, settings, night, w, h, data)
    local trace, roots, created, freed = {}, 0, 0, 0
    local function record(...)
        local args={...}
        for i=1,#args do args[i]=tostring(args[i]) end
        trace[#trace+1]=table.concat(args,"|")
    end
    local mt=setmetatable({sqrt=function(x) roots=roots+1;return math.sqrt(x) end},{__index=math})
    local fixed=os.time{year=2026,month=12,day=13,hour=12,min=48,sec=0}
    local clockos={time=function(t) return t and os.time(t) or fixed end,
        date=function(fmt,t) return os.date(fmt,t or fixed) end}
    local env={DigitalClock={},math=mt,os=clockos,
        Blitbuffer={COLOR_BLACK="black",COLOR_WHITE="white",COLOR_GRAY="gray"},
        ICONS=setmetatable({unknown={0,0,32}},{__index=function() return {0,0,16,16,16,16} end}),
        WEATHER_CITY="São Paulo",WEATHER_RETRY=300,
        weatherIcon=function()return "sun"end,weatherDescription=function()return "Parcialmente nublado"end,
        Font={getFace=function(_,_,size)return size end},
        TextWidget={new=function(_,p)
            created=created+1
            return {getSize=function()return {w=#p.text*p.face*0.52,h=p.face}end,
                paintTo=function(_,_,x,y) record("text",p.text,p.face,p.bold,p.fgcolor,x,y) end,
                free=function() freed=freed+1 end}
        end}}
    setmetatable(env,{__index=_G})
    local geometry=extract(source,"local function panelPainter(","local function unit(")
    local layout=extract(candidate,"local function unit(","function DigitalClock:_panelRedraw()")
    local f=assert(loadstring(geometry..layout));setfenv(f,env);f()
    local current={"C","25","0","20","30","26","60","12","90","1"}
    local forecast={current=current,hourly={},daily={}}
    for i=1,7 do
        forecast.hourly[i]={"H",string.format("2026-12-13T%02d:00",11+i),"25","0","1"}
        forecast.daily[i]={"D",string.format("2026-12-%02d",12+i),"20","30","0","20"}
    end
    local c=setmetatable({panel_open=true,page=page,settings_open=settings,night_active=night,
        dimen={w=w,h=h},time_dimen={y=30,h=240},date_dimen={y=360},
        preview={wifi=true,night_mode="auto",eco=true,auto=true,startup=true,alerts=true,brightness=30,timeout=60,interval=30},
        powerd={getCapacity=function()return 70 end},scene=2,
        lights={{name="Cabeceira",on=true,level=50},{name="Mesa",on=false,level=0},{name="Parede",status="A consultar"}},
        forecast=data and forecast or nil,forecast_stamp=data and fixed-3600 or nil,
        [1]={paintTo=function()record("clock-widget")end},
        _getDateString=function()return "domingo, 13 de dezembro de 2026"end,
        _wifiState=function()return true end,_wifiConnected=function()return true end,
        _alertStatus=function()return "Ativado"end,
        _activeAlerts=function()return data and {{"x","y","Chuva","Atenção"}} or {} end,
        _weatherInterval=function()return 1800 end},{__index=env.DigitalClock})
    local bb={paintRect=function(_,...)record("rect",...)end,invertRect=function(_,...)record("invert",...)end}
    c:paintTo(bb,3,5)
    assert(created==freed,"widget lifetime")
    return table.concat(trace,"\n"),roots,#trace
end
local scenarios,total_old,total_new=0,0,0
for _,size in ipairs({{1024,758},{800,600},{1200,900}}) do
    for page=1,5 do
        for _,night in ipairs({false,true}) do
            for _,data in ipairs({false,true}) do
                local a,x,n=paint(base,math.min(page,4),page==5,night,size[1],size[2],data)
                local b,y,m=paint(candidate,math.min(page,4),page==5,night,size[1],size[2],data)
                assert(a==b and n==m,"drawing trace mismatch page "..page)
                assert(y<=x,"corner calculation regression")
                scenarios=scenarios+1;total_old=total_old+x;total_new=total_new+y
            end
        end
    end
end
assert(total_new<total_old,"no geometry improvement")
print("OK paint: "..scenarios.." identical drawing traces; sqrt "..total_old.." -> "..total_new)

-- Execute the real alert scheduler with fake time, Wi-Fi and subprocesses.
local function alertSchedule(eco)
    local scheduled,launches={},0
    local env={DigitalClock={},UIManager={
        unschedule=function(_,fn) scheduled[fn]=nil end,
        scheduleIn=function(_,delay,fn) assert(not scheduled[fn],"duplicate callback");scheduled[fn]=delay end
    },ffiUtil={
        runInSubProcess=function() launches=launches+1;return 42,7 end,
        isSubProcessDone=function()return true end,
        readAllFromFD=function()return "OK\t0" end
    }}
    setmetatable(env,{__index=_G})
    local code=extract(candidate,"function DigitalClock:_queueAlerts(delay)","function DigitalClock:_showAlertDetails()")
    local f=assert(loadstring(code));setfenv(f,env);f()
    local wifi,connected=false,false
    local clock=setmetatable({panel_open=true,preview={eco=eco,alerts=true,wifi=true},
        _wifiState=function()return wifi end,_wifiConnected=function()return connected end,
        _panelRedraw=function()end},{__index=env.DigitalClock})
    local function fire(fn,delay)
        assert(scheduled[fn]==delay,"expected schedule "..delay)
        scheduled[fn]=nil;fn()
    end
    clock:_setupAlerts()
    fire(clock.refreshAlerts,8)
    local offline=eco and 120 or 60
    assert(scheduled[clock.refreshAlerts]==offline and launches==0 and clock.alert_failed)
    wifi=true;connected=false
    fire(clock.refreshAlerts,offline)
    assert(scheduled[clock.refreshAlerts]==offline and launches==0)
    wifi=true;connected=true
    -- Manual Wi-Fi enable/resume already reschedules in eight seconds.
    clock:_queueAlerts(8)
    fire(clock.refreshAlerts,8)
    assert(launches==1 and clock.alert_pid==42)
    clock:_queueAlerts(8)
    assert(not scheduled[clock.refreshAlerts],"no overlap")
    fire(clock.pollAlerts,1)
    assert(clock.alert_pid==nil and not clock.alert_failed and clock.alert_stamp)
    assert(scheduled[clock.refreshAlerts]==(eco and 1800 or 900))
    for _,field in ipairs({"alerts","wifi"}) do
        clock.preview[field]=false;clock:_queueAlerts(1)
        assert(not scheduled[clock.refreshAlerts]);clock.preview[field]=true
    end
    clock.return_suspended=true;clock:_queueAlerts(1)
    assert(not scheduled[clock.refreshAlerts]);clock.return_suspended=false
    clock.panel_open=false;clock:_queueAlerts(1)
    assert(not scheduled[clock.refreshAlerts])
    print("OK alerts: eco="..tostring(eco).."; offline="..offline.."s; connected="..(eco and 1800 or 900).."s; guards and reconnect")
end
alertSchedule(true)
alertSchedule(false)

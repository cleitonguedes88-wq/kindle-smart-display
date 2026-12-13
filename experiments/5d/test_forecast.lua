
local o=setmetatable({},{__index=DigitalClock})
local head="0\tSão Paulo 25°C | Céu limpo"
local c="C|25|0|18|28|?|50|?|?|1"
local h="H|2026-12-13T12:00|25|0|1"
local d="D|2026-12-13|18|28|0|?"
local good=table.concat({head,c,h,d},"\n")
assert(o:_parseForecast(good) and #o.forecast.hourly==1 and #o.forecast.daily==1)
local previous,stamp=o.forecast,o.forecast_stamp
local bad={head,head.."\n"..h,head.."\n"..c.."\nH",head.."\n"..c.."\nH||25|0|1",
    head.."\n"..c.."\nH|2026-02-30T12:00|25|0|1",head.."\n"..c.."\nH|2026-12-13T25:00|25|0|1",
    head.."\n"..c.."\nD|2026-13-01|18|28|0|?",head.."\n"..c.."\n"..c,
    "1\tDifferent\n"..c,head.."\nC|25|0|18|28",head.."\n"..c.."\n"..string.rep(h.."\n",25)..d,
    head.."\n"..c.."\nH|2026-12-13T12:00|1e999|0|1",string.rep("x",65537)}
for _,v in ipairs(bad)do assert(not o:_parseForecast(v) and o.forecast==previous and o.forecast_stamp==stamp)end
assert(not o:_parseForecast(good,os.time()+100))
assert(not o:_parseForecast(good,0/0))
assert(o:_parseForecast(head.."\n"..c))
o.persistence={readSetting=function()error("read failed")end};o:_restoreWeatherCache();assert(not o.label)
o.persistence={readSetting=function()return {payload=bad[3],stamp=os.time()}end};o:_restoreWeatherCache();assert(not o.label)
o.persistence={readSetting=function()return {payload=good,stamp=os.time()}end};o:_restoreWeatherCache()
assert(o.label==head:sub(3).." (ant.)" and o.code==0)
print("OK forecast: valid and partial payloads, 15 invalid inputs, 3 cache cases; last good state retained")

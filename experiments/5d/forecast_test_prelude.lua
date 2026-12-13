local DigitalClock={}
local logger={warn=function()end}
function DigitalClock:_setWeatherText(t,c)self.label=t;self.code=c end

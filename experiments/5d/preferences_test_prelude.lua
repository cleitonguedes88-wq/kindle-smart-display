local DigitalClock={}
local context
local logger={warn=function()end}
local DataStorage={getSettingsDir=function()return "/test" end}
local LuaSettings={open=function()
    if context.openError then error("open error")end
    return context.store
end}
local InfoMessage={new=function(_,v)return v end}
local UIManager={show=function(_,v)context.notice=v.text end}

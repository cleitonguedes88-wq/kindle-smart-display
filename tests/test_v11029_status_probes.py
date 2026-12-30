"""Active renderer/status probe budgets; simulated hardware, not device timings."""
from pathlib import Path
import re, shutil, subprocess, tempfile
p=Path(__file__).parent
src=(p.parent/"ksd-main.lua").read_text()
def fn(name):
    m=re.search(r"^function DigitalClock:"+re.escape(name)+r"\([^\n]*\)\n.*?^end[ \t]*$",src,re.M|re.S)
    assert m,name
    return m.group()
lua=r'''
local DigitalClock={}
local Geom={new=function(_,v)return v end}
local dirty={}
local UIManager={setDirty=function(_,_,mode,region)dirty[#dirty+1]={mode,region}end}
local WEATHER_RETRY=300
local power_reads,wifi_reads=0,0
function DigitalClock:_themeSpec() return {id=self.preview.theme} end
function DigitalClock:_wifiConnected() wifi_reads=wifi_reads+1;return self.online end
function DigitalClock:_weatherInterval()return 1800 end
'''+"\n".join(fn(n) for n in ("_weatherPresentationStale","_clockStatusKeys","_refreshClockStatus"))+r'''
local now=os.time{year=2026,month=12,day=30,hour=12}
local d=setmetatable({preview={theme="classic",wifi=true},online=true,forecast_stamp=now,
    dimen={w=1024,h=758},weather_dimen={x=0,y=580,w=1024,h=130},
    powerd={getCapacity=function()power_reads=power_reads+1;return 87 end}}, {__index=DigitalClock})
for _,id in ipairs({"classic","reveillon"}) do
    d.preview.theme=id;power_reads=0;wifi_reads=0;dirty={}
    d.visual_weather_key=nil
    for _=1,1440 do d:_refreshClockStatus(now) end
    assert(power_reads==0,"unused battery queries: "..power_reads)
    assert(wifi_reads==1440 and #dirty==1 and dirty[1][2]==d.weather_dimen)
    d.online=false;d:_refreshClockStatus(now);assert(#dirty==2 and d.visual_weather_key:match(":true$"))
    d.online=true;d:_refreshClockStatus(now);assert(#dirty==3 and d.visual_weather_key:match(":false$"))
end
d.preview.theme="editorial";dirty={};power_reads=0;d.visual_header_key=nil
d:_refreshClockStatus(now);assert(power_reads==1 and #dirty==1 and d.visual_header_key=="87%:true")
d:_refreshClockStatus(now);assert(power_reads==2 and #dirty==1)
d.powerd.getCapacity=function() error("unavailable") end;d:_refreshClockStatus(now)
assert(d.visual_header_key=="—:true" and #dirty==2)
print("OK: 1440 classic or festive status ticks -> 0 unused battery probes; weather/editorial behavior preserved")
'''
runner=next(shutil.which(x) for x in ("luajit","texlua","lua") if shutil.which(x))
with tempfile.TemporaryDirectory() as tmp:
    f=Path(tmp)/"status.lua";f.write_text(lua)
    subprocess.run([runner,str(f)],check=True,timeout=15)

# Reuse real painter and portable drawing mocks from the visual regression.
# Do not extract a historical payload as the active painter.
h=(p/"test_v11012_settings_preview.py").read_text()
h=h.replace('re.search(r"^local CLOCK_CARD=.+$",src,re.M).group(),','re.search(r"^local CLOCK_CARD=.+$",src,re.M).group(),re.search(r"^local FESTIVE_CARD=.+$",src,re.M).group(),')
h=h.replace('fn(src,"_paintDisplay",False),fn(src,"_paintMagicControls",False),fn(src,"onPanelTap",False)','section("local FESTIVE_ART={","function DigitalClock:_paintDisplay"),fn(src,"_paintDisplay",False),fn(src,"_paintMagicControls",False),fn(src,"onPanelTap",False)')
start=h.index('for _,wh in ipairs({{1024,758}')
stop=h.index("runner=next(",start)
h=h[:start]+r"""
local count,staleCount=0,0
local previousStale=DigitalClock._weatherPresentationStale
function DigitalClock:_weatherPresentationStale(...)staleCount=staleCount+1;return previousStale(self,...)end
function DigitalClock:_wifiConnected()count=count+1;return self.online end
local function check(d,page,menu,expected,expectedStale)
    cfg(d,page);d.settings_menu=menu;count=0;staleCount=0
    local bb=render(d,false,false)
    assert(count==expected,"wifi probes "..d.preview.theme.."/"..page..": "..count)
    assert(staleCount==expectedStale,"unused weather work")
    return bb
end
for _,wh in ipairs({{1024,758},{758,560},{768,576},{1280,960}}) do
    local d=make(wh[1],wh[2])
    for _,id in ipairs({"classic","editorial","reveillon"}) do
        d.preview.theme=id
        for _,state in ipairs({"online","offline","unknown"}) do
            d.online=state=="online" and true or state=="offline" and false or nil
            if state=="offline" then d.online=false end
            check(d,2,nil,0,0);check(d,5,nil,0,0)
            check(d,7,nil,0,0)
            check(d,1,nil,1,1);check(d,3,nil,1,1);check(d,4,nil,1,1)
            check(d,6,nil,1,0)
            if id~="editorial" then check(d,6,"system",1,0);check(d,6,"climate",1,0) end
        end
    end
    d:_clearPainterCache();assert(active==0)
end
print("OK: direct Wi-Fi observation zero on unused pages, one per relevant paint (true/false/nil); four resolutions")
''']
"""+h[stop:]
exec(compile(h,str(p/"test_v11012_settings_preview.py"),"exec"),{"__file__":str(p/"test_v11012_settings_preview.py")})

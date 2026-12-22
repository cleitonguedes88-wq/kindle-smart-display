"""Exercise the actual clock painter and minute-dirty geometry with a fake KOReader backend."""
from pathlib import Path
import re, shutil, subprocess, tempfile

root = Path(__file__).resolve().parents[1]
src = (root / "ksd-main-v1102.lua").read_text()
def fn(name, local=True):
    prefix = "local function " if local else "function DigitalClock:"
    m = re.search(r"^" + re.escape(prefix + name) + r"\([^\n]*\)\n.*?^end[ \t]*$", src, re.M | re.S)
    assert m, name
    return m.group(0)
layout = re.search(r"^local CLOCK_CARD=.+$", src,re.M).group()
# Check that the same compact motif used by all other page headers is reused.
assert 'if theme.motif and not self.settings_open then motif() end' in src
assert "compileClockArcs" not in src and "visual_arc_cache" not in src
assert src.count('        motif()\n') == 0
assert re.search(r'text\("V1\.(?:7\.[34]|8\.0|9\.[0123456]|10\.[012])"', src)
parts = [r'''
local DigitalClock={}
local Geom={new=function(self,t) return t end}
local Blitbuffer={COLOR_WHITE=255,COLOR_BLACK=0,Color8=function(n) return n end}
local TextWidget={}
function TextWidget:new(t)
    -- Synthetic proportional metrics to exercise centering and scale-down;
    -- the physical Kindle's actual font is not bundled with this test.
    function t:getSize() return {w=math.ceil(#t.text*t.face*0.60),h=math.ceil(t.face*1.16)} end
    function t:free() end
    function t:paintTo(bb,x,y)
        local m=self:getSize()
        if bb.texts then bb.texts[#bb.texts+1]={value=self.text,x=x,y=y,w=m.w,h=m.h} end
        bb:paintRect(x,y,m.w,m.h,self.fgcolor)
    end
    return t
end
local function ksdFace(sz,bold) return sz,bold end
local ICONS=setmetatable({},{__index=function() return {0,0,5} end})
local function weatherIcon() return "unknown" end
local WEATHER_RETRY=0
local WEATHER_CITY="São Paulo"
local PAINTER_TEXT_LIMIT=32
''', src[src.index('local KSD_THEMES='):src.index('local function defaultPreferences()')], fn('weatherDescription'), re.search(r'^local function labelFor.*$',src,re.M).group(), layout, src[src.index('local SETTINGS_LAYOUT='):src.index('local WOL_LAYOUT=')], re.search(r"^local WOL_LAYOUT=.+$",src,re.M).group(), fn("cachedPanelText"), fn("panelPainter"), re.search(r"^local function unit.*$",src,re.M).group(), fn("iconFor"), fn("panelGray"), fn("_clearPainterCache",False), fn("_weatherPresentationStale",False), fn("_paintDisplay",False), fn("paintTo",False), fn("_updateClockDigits",False), r'''
function DigitalClock:_weatherInterval() return 900 end
function DigitalClock:_wifiConnected() return true end
function DigitalClock:_alertsStale() return false end
function DigitalClock:_getDateString() return "sexta-feira, 18 de dezembro de 2026","calendar" end
function DigitalClock:_activeAlerts() return {{1,2,"Tempestade","Perigo Potencial"}} end
local olddate=os.date
os.date=function(fmt,...) if fmt=="%H%M" then return "1251" elseif fmt=="%H:%M" then return "12:51" end return olddate(fmt,...) end
local function run(w,h)
  local ox,oy=7,9
  local d=setmetatable({panel_open=true,[1]=true,page=1,
    dimen={w=w,h=h},preview={wifi=true},powerd={getCapacity=function() return 98 end},
    forecast_stamp=os.time(),forecast={current={[2]=26,[3]=61,[4]=18,[5]=30}}},
    {__index=DigitalClock})
  local sx,sy=w/1024,h/758
  local bb={rects={},inversions=0}
  function bb:paintRect(x,y,ww,hh,c)
    assert(x>=ox and y>=oy and x+ww<=ox+w and y+hh<=oy+h and ww>0 and hh>0, "out of bounds")
    self.rects[#self.rects+1]={x=x-ox,y=y-oy,w=ww,h=hh,c=c}
  end
  function bb:invertRect(x,y,ww,hh)
    assert(x==ox and y==oy and ww==w and hh==h)
    self.inversions=self.inversions+1
  end
  d:paintTo(bb,ox,oy)
  assert(bb.inversions==0)
  local n=#bb.rects
  local base=bb.rects[1]
  assert(base.x==0 and base.y==0 and base.w==w and base.h==h and base.c==255)
  local motif,clock_glyphs=0,0
  local top,bottom=math.floor(CLOCK_CARD.y*sy),math.ceil((CLOCK_CARD.y+CLOCK_CARD.alert_h)*sy)
  for i=2,n do
    local r=bb.rects[i]
    if r.y<bottom and r.y+r.h>top then
      assert(r.c==0,"non-uniform decoration inside clock")
      if r.h>180*sy and r.w>90*sx then clock_glyphs=clock_glyphs+1 end
      assert(r.y>=top and r.y+r.h<=bottom,"layout crosses clock region")
    end
    if r.y>=math.floor(15*sy) and r.y+r.h<=math.floor(37*sy) and r.x>=math.floor(902*sx) then
      assert(r.c<255 and r.c>0);motif=motif+1
    end
  end
  assert(motif>0 and clock_glyphs==4, "missing motif or large digits")
  d.night_active=true
  d:paintTo(bb,ox,oy)
  assert(#bb.rects==n*2 and bb.inversions==1)
  for i=1,n do for _,k in ipairs({"x","y","w","h","c"}) do assert(bb.rects[i][k]==bb.rects[i+n][k]) end end
  d.last_digit_time="1250"
  local count,r=d:_updateClockDigits("1251")
  assert(count==1 and r.x==ox+math.floor(770*sx) and r.y==oy+top and r.h==math.ceil((CLOCK_CARD.y+CLOCK_CARD.h)*sy)-top)
  assert(r.x+r.w==ox+math.ceil(990*sx))
  assert(d:_updateClockDigits("1251")==0)
  d.last_digit_time="2359"
  count,r=d:_updateClockDigits("0000")
  assert(count==4 and r.x==ox+math.floor(34*sx) and r.x+r.w==ox+math.ceil(990*sx))
  assert(r.y==oy+top and r.y+r.h<=oy+math.ceil(568*sy))
  print("OK "..w.."x"..h..": clean clock, compact motif, enlarged digits, inversion, exact minute dirty regions")
  d.page=5;d.wol_device={mac="021234567890"};d.night_active=false
  bb.rects={};bb.inversions=0;d:paintTo(bb,ox,oy)
  local day=bb.rects
  assert(#day>50 and bb.inversions==0)
  d.night_active=true;bb.rects={};d:paintTo(bb,ox,oy)
  assert(#bb.rects==#day and bb.inversions==1)
  for i,r in ipairs(day) do for _,k in ipairs({"x","y","w","h","c"}) do assert(r[k]==bb.rects[i][k]) end end
  print("OK "..w.."x"..h..": device page geometry and exact night inversion")
  d.page=1;d.preview.theme="editorial";d.night_active=false;d:_clearPainterCache()
  bb.rects={};bb.texts={};bb.inversions=0;d:paintTo(bb,ox,oy)
  local clock,date,alert=false,false,false
  for _,t in ipairs(bb.texts) do
    if t.value=="12:51" then
      assert(t.x>=ox+math.floor(40*sx) and t.x+t.w<=ox+math.ceil(984*sx))
      assert(t.y>=oy+math.floor(68*sy) and t.y+t.h<=oy+math.ceil(348*sy))
      clock=true
    elseif t.value:find("sexta%-feira") then
      assert(t.y>=oy+math.floor(350*sy) and t.y+t.h<=oy+math.ceil(405*sy))
      date=true
    elseif t.value:find("INMET",1,true) then
      assert(t.y>=oy+math.floor(669*sy) and t.y+t.h<=oy+math.ceil(705*sy))
      alert=true
    end
  end
  assert(clock and date and alert and d.alert_hit[2]==669)
  local day=bb.rects
  d.night_active=true;bb.rects={};bb.texts={};d:paintTo(bb,ox,oy)
  assert(bb.inversions==1 and #day==#bb.rects)
  for i,r in ipairs(day) do for _,k in ipairs({"x","y","w","h","c"}) do assert(r[k]==bb.rects[i][k]) end end
  d.forecast=nil;d.forecast_stamp=nil;bb.rects={};bb.texts={};d:paintTo(bb,ox,oy)
  local missing=false
  for _,t in ipairs(bb.texts) do if t.value=="Aguardando previsão" then missing=true end end
  assert(missing)
  d.settings_open=true;d.theme_picker=true;bb.rects={};bb.texts={};d:paintTo(bb,ox,oy)
  local classic,editorial=false,false
  for _,t in ipairs(bb.texts) do if t.value=="Clássico" then classic=true elseif t.value=="Editorial" then editorial=true end end
  assert(classic and editorial)
  print("OK "..w.."x"..h..": Editorial clock, date, alert, missing weather, picker geometry and day/night inversion")
end
assert(CLOCK_CARD.y>37 and CLOCK_CARD.y+CLOCK_CARD.h<581 and CLOCK_CARD.y+CLOCK_CARD.alert_h<540)
assert(CLOCK_CARD.w>207 and CLOCK_CARD.h>306 and CLOCK_CARD.font>252)
for i=1,3 do assert(CLOCK_CARD.x[i]+CLOCK_CARD.w<CLOCK_CARD.x[i+1]) end
for _,wh in ipairs({{1024,758},{758,560},{768,576},{1280,960}}) do run(wh[1],wh[2]) end
''']
runner=next((shutil.which(s) for s in ("luajit","texlua","lua") if shutil.which(s)),None)
assert runner
with tempfile.TemporaryDirectory() as tmp:
    script=Path(tmp)/"check.lua"; script.write_text("\n".join(parts))
    subprocess.run([runner,str(script)],check=True,timeout=15)

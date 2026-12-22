"""Exercise real tall-digit builder, bounded BB8 cache, fallback and alert geometry."""
from pathlib import Path
import re, shutil, subprocess, tempfile
src=(Path(__file__).resolve().parents[1]/'ksd-main.lua').read_text()
def fn(name,local=True):
    p=('local function ' if local else 'function DigitalClock:')+name
    m=re.search(r'^'+re.escape(p)+r'\([^\n]*\)\n.*?^end[ \t]*$',src,re.M|re.S)
    assert m,name
    return m.group()
prefix=r'''
local DigitalClock={}
local Geom={new=function(_,v)return v end}
local Blitbuffer={COLOR_WHITE=255,COLOR_BLACK=0,TYPE_BB8=1,Color8=function(n)return n end}
local alloc,freed,scaled,widgets,freewidgets,fail=0,0,0,0,0,false
function Blitbuffer.new(w,h,t)
    assert(w>0 and h>0 and t==1)
    alloc=alloc+1
    local b={w=w,h=h}
    function b:free() assert(not self.freed);self.freed=true;freed=freed+1 end
    function b:fill(c) self.bg=c end
    function b:getWidth()return self.w end
    function b:getHeight()return self.h end
    function b:paintRect(x,y,w,h,c) self.ink={x,y,w,h,c} end
    function b:getPixel(x,y)
        assert(x>=0 and y>=0 and x<self.w and y<self.h)
        local r=self.ink
        return {a=r and x>=r[1] and x<r[1]+r[3] and y>=r[2] and y<r[2]+r[4] and r[5] or self.bg}
    end
    function b:viewport(x,y,w,h)
        assert(x>=0 and y>=0 and x+w<=self.w and y+h<=self.h)
        local r=self.ink
        assert(x==r[1] and y==r[2] and w==r[3] and h==r[4], "incorrect crop")
        return {scale=function(_,dw,dh)
            if fail then error("unsupported backend") end
            scaled=scaled+1
            assert(dw<=w and dh>h,"expected taller, condensed glyph")
            return Blitbuffer.new(dw,dh,1)
        end}
    end
    return b
end
local TextWidget={}
function TextWidget:new(t)
    if #t.text==1 and t.text:match("^%d$") and t.face>130 then assert(t.bold==false,"clock digit must use regular weight") end
    widgets=widgets+1
    function t:getSize() return {w=math.ceil(#self.text*self.face*.62),h=math.ceil(self.face*1.15)} end
    function t:paintTo(bb,x,y)
        local m=self:getSize()
        local width=math.floor(m.w*(self.text=="1" and .40 or .85))
        bb:paintRect(x+math.floor((m.w-width)/2),y+math.floor(m.h*.18),width,math.floor(m.h*.68),self.fgcolor)
        if bb.texts then bb.texts[#bb.texts+1]=self.text end
    end
    function t:free() assert(not self.freed);self.freed=true;freewidgets=freewidgets+1 end
    return t
end
local function ksdFace(s,b)return s,b end
local PAINTER_TEXT_LIMIT=32
local ICONS=setmetatable({},{__index=function()return {0,0,5} end})
local WEATHER_RETRY=300
local WEATHER_CITY="São Paulo"
local function weatherIcon()return "unknown" end
'''
parts=[prefix,src[src.index('local KSD_THEMES='):src.index('local function defaultPreferences()')],
re.search(r'^local CLOCK_CARD=.+$',src,re.M).group(),
fn('cachedPanelText'),fn('panelPainter'),fn('panelGray'),fn('weatherDescription'),
re.search(r'^local function unit.*$',src,re.M).group(),fn('iconFor'),re.search(r'^local function labelFor.*$',src,re.M).group(),
fn('_clearPainterCache',False),fn('_updateClockDigits',False),fn('_weatherPresentationStale',False),fn('_paintDisplay',False),fn('paintTo',False),r'''
function DigitalClock:_wifiConnected()return true end
function DigitalClock:_weatherInterval()return 1800 end
function DigitalClock:_alertsStale()return false end
function DigitalClock:_activeAlerts()return self.alert and {{1,2,"Chuva","Perigo Potencial"}} or {} end
function DigitalClock:_getDateString()return "domingo, 20 de dezembro de 2026","calendar" end
local old_date=os.date
local hm="1006"
os.date=function(fmt,...) if fmt=="%H%M" then return hm end return old_date(fmt,...) end
local function run(w,h)
    local d=setmetatable({panel_open=true,[1]=true,page=1,preview={wifi=true,theme="classic"},dimen={w=w,h=h},
        powerd={getCapacity=function()return 98 end},forecast_stamp=os.time(),
        forecast={current={[2]="24",[3]="3",[4]="20",[5]="28"}}},{__index=DigitalClock})
    local sx,sy=w/1024,h/758
    local bb={text={},rects={},texts={},blits={},inversions=0}
    function bb:paintRect(x,y,rw,rh,c)
        assert(x>=0 and y>=0 and x+rw<=w and y+rh<=h and rw>0 and rh>0)
        self.rects[#self.rects+1]={x=x,y=y,w=rw,h=rh,c=c}
    end
    function bb:blitFrom(g,x,y,a,b,gw,gh)
        assert(not g.freed and a==0 and b==0 and gw==g.w and gh==g.h)
        assert(x>=0 and y>=0 and x+gw<=w and y+gh<=h)
        self.blits[#self.blits+1]={x=x,y=y,w=gw,h=gh}
    end
    function bb:invertRect(x,y,rw,rh)
        assert(x==0 and y==0 and rw==w and rh==h);self.inversions=self.inversions+1
    end
    local function render()
        bb.rects={};bb.blits={};bb.texts={};bb.inversions=0
        d:paintTo(bb,0,0)
    end
    hm="1006";local before=scaled;render();assert(#bb.blits==4 and scaled-before==3)
    local first=bb.blits[1];assert(first.w<bb.blits[2].w)
    for i,g in ipairs(bb.blits) do
        assert(g.y==math.floor((CLOCK_CARD.y+31)*sy) and g.h==math.floor((CLOCK_CARD.h-62)*sy))
        assert(g.x>=math.floor((CLOCK_CARD.x[i]+17)*sx) and g.x+g.w<=math.ceil((CLOCK_CARD.x[i]+CLOCK_CARD.w-17)*sx))
    end
    for _,t in ipairs(bb.texts) do assert(t~="Kindle" and t~="Smart Display" and t~="98%") end
    local shades={}
    for _,r in ipairs(bb.rects) do
        if r.y<math.floor(CLOCK_CARD.y*sy) and r.w<w then
            assert(r.x>=math.floor(902*sx) and r.y+r.h<=math.ceil(37*sy) and r.c>=153 and r.c<=238)
            shades[r.c]=true
        end
    end
    local count=0;for _ in pairs(shades) do count=count+1 end;assert(count==6)
    before=scaled;render();assert(scaled==before and #bb.blits==4)
    d.night_active=true;render();assert(scaled==before and #bb.blits==4 and bb.inversions==1)
    d.night_active=false
    for i=0,9 do hm=string.rep(tostring(i),4);render() end
    assert(alloc-freed==10)
    d.alert=true;hm="1006";render();assert(#bb.blits==4 and d.alert_hit[2]==540 and alloc-freed==3)
    for _,g in ipairs(bb.blits) do assert(g.y+g.h<math.floor(540*sy)) end
    d.alert=false;render();assert(alloc-freed==3)
    d.last_digit_time="1005";local n,region=d:_updateClockDigits("1006")
    assert(n==1 and region.y==math.floor(CLOCK_CARD.y*sy) and region.y+region.h<=math.ceil(568*sy))
    d:_clearPainterCache();assert(alloc==freed and widgets==freewidgets)
    fail=true;render();assert(#bb.blits==0 and d.visual_painter_cache.digit_failed)
    d:_clearPainterCache();assert(alloc==freed and widgets==freewidgets);fail=false
    print("OK "..w.."x"..h..": actual tall-digit path, 6 levels, cache/release, alerts, fallback, inversion and dirty geometry")
end
for _,wh in ipairs({{1024,758},{758,560},{768,576},{1280,960}}) do run(wh[1],wh[2]) end
''']
runner=next(shutil.which(x) for x in ('luajit','texlua','lua') if shutil.which(x))
with tempfile.TemporaryDirectory() as tmp:
    p=Path(tmp)/'classic.lua';p.write_text('\n'.join(parts));subprocess.run([runner,str(p)],check=True,timeout=30)

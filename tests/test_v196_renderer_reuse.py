"""Compare actual V1.9.5 and V1.9.6 painter functions, with strict resource accounting."""
from pathlib import Path
import re, shutil, subprocess, tempfile
root=Path(__file__).resolve().parents[1]
old=(root/"ksd-main-v195.lua").read_text()
new=(root/"ksd-main.lua").read_text()
def extract(src,name,local=True):
    prefix="local function " if local else "function DigitalClock:"
    m=re.search(r"^"+re.escape(prefix+name)+r"\([^\n]*\)\n.*?^end[ \t]*$",src,re.M|re.S)
    assert m,name
    return m.group()
prefix=r'''
local PAINTER_TEXT_LIMIT=32
local DigitalClock={}
local TextWidget={}
local builds,live,peak,sqrts=0,0,0,0
local original_sqrt=math.sqrt
local math=setmetatable({sqrt=function(v) sqrts=sqrts+1; return original_sqrt(v) end},{__index=math})
local Blitbuffer={COLOR_WHITE=255,COLOR_BLACK=0}
local ICONS={unknown={0,0,3}}
local function ksdFace(size,bold) return size,bold end
function TextWidget:new(t)
    builds=builds+1;live=live+1;peak=math.max(peak,live)
    function t:getSize() return {w=math.floor(#self.text*self.face*.45),h=math.floor(self.face*1.05)} end
    function t:free() assert(not self.freed,"double free");self.freed=true;live=live-1 end
    function t:paintTo(bb,x,y)
        assert(not self.freed,"use after free")
        bb:drawtext(self.text,self.face,self.bold,self.fgcolor,x,y)
    end
    return t
end
local function buffer()
    local bb={calls={}}
    function bb:paintRect(...) self.calls[#self.calls+1]={"rect",...} end
    function bb:drawtext(...) self.calls[#self.calls+1]={"text",...} end
    return bb
end
local function equal(a,b)
    assert(#a==#b,"different draw count "..#a.." vs "..#b)
    for i,r in ipairs(a) do for j,v in ipairs(r) do
        assert(v==b[i][j],"different draw at "..i..":"..j)
    end end
end
local function cache(slot) return {texts={},corners={},outlines={},count=0,tick=0,slot_mode=slot} end
local function reset(c)
    for _,e in pairs(c.texts) do e.widget:free() end
    c.texts={};c.count=0
end
'''
parts=[prefix,"local oldPainter, newPainter","do",extract(old,"cachedPanelText"),extract(old,"panelPainter"),"oldPainter=panelPainter\nend","do",extract(new,"cachedPanelText"),extract(new,"panelPainter"),"newPainter=panelPainter\nend",
       extract(new,"_clearPainterCache",False),extract(new,"paintTo",False),r'''
-- Compare every drawing call, including semi-transparent rounding represented
-- by coordinates, for the approved geometry and different device scaling.
local shapes={{34,150,220,382,42,3},{263,150,220,382,42,3},{541,150,220,382,42,3},{770,150,220,382,42,3},
 {34,190,306,77,20,2},{60,45,38,34,5,2},{391,236,72,70,18,2},
 {542,210,216,146,24,2},{542,454,105,149,19,2},{76,238,136,88,10,4},
 {132,271,760,216,24,2},{146,337,350,60,14,1},{9,12,20,20,10,10},{1,1,2,2,1,1},{1,1,4,4,0,0}}
for _,wh in ipairs({{1024,758},{758,560},{768,576},{1280,960}}) do
    local a,b=buffer(),buffer();local ca,cb=cache(),cache()
    local ar={oldPainter(a,7,9,wh[1],wh[2],ca)}
    local br={newPainter(b,7,9,wh[1],wh[2],cb)}
    for _,s in ipairs(shapes) do ar[7](unpack(s));br[7](unpack(s)) end
    equal(a.calls,b.calls)
    local previous=sqrts
    for _,s in ipairs(shapes) do br[7](unpack(s)) end
    assert(sqrts==previous,"warm outline recomputed")
    print("OK exact outline operations at "..wh[1].."x"..wh[2])
end
-- Scan-resistant page: 48 slots; retain exactly 32 under repeated full painting.
local a,b=buffer(),buffer();local ca,cb=cache(),cache(true)
local function render(p,bb,c,changed,long)
    bb.calls={}
    local _,_,text=p(bb,0,0,1024,758,c)
    for i=1,48 do
        local v="campo "..i
        if changed and i==1 then v="novo estado" end
        if long and i==2 then v=string.rep("a",140) end
        text(v,20+(i%4)*240,10+math.floor(i/4)*50,200,40,15,true,"left")
        assert(c.count<=32)
    end
end
render(oldPainter,a,ca);render(newPainter,b,cb);equal(a.calls,b.calls)
local prior=builds;render(oldPainter,a,ca);local old_builds=builds-prior
prior=builds;render(newPainter,b,cb);local new_builds=builds-prior
equal(a.calls,b.calls)
assert(old_builds==48 and new_builds==16 and ca.count==32 and cb.count==32)
render(oldPainter,a,ca,true,true);render(newPainter,b,cb,true,true);equal(a.calls,b.calls)
render(oldPainter,a,ca,false,false);render(newPainter,b,cb,false,false);equal(a.calls,b.calls)
reset(ca);reset(cb);assert(live==0)
print("OK bounded text cache: unchanged 48-slot repaint "..old_builds.." -> "..new_builds.." widget builds, dynamic and transient text equivalent")
-- Clock unchanged: same value and typography intentionally share one entry.
local c=cache();local bb=buffer()
local _,_,text=newPainter(bb,0,0,1024,758,c)
text("0",10,20,200,350,300,true);local before=builds
text("0",250,20,200,350,300,true)
assert(builds==before and c.count==1)
local d=setmetatable({visual_painter_cache=c,panel_open=true,[1]=true,night_active=false,dimen={w=1024,h=758},visual_stats={paints=0,cpu_samples=0,cpu_sum=0,cpu_peak=0}}, {__index=DigitalClock})
d:_clearPainterCache();assert(live==0 and not d.visual_painter_cache)
function d:_paintDisplay() end
d:paintTo(bb,0,0);d:paintTo(bb,0,0)
assert(d.visual_stats.paints==2 and d.visual_stats.cpu_samples==2 and d.visual_stats.cpu_sum>=0)
d.panel_open=false;d:paintTo(bb,0,0);assert(d.visual_stats.paints==2)
print("OK clock reuse, cache ownership/release and completed-paint metrics")
''']
# Exercise the actual cache selection preamble across layouts and sizes.
preamble=new[new.index("function DigitalClock:_paintDisplay(bb,x,y)"):new.index("    local rect,frame,text,icon,dot,roundfill,outline,tallDigit=panelPainter(bb,x,y,self.dimen.w,self.dimen.h,cache)")]
parts += [preamble+"\n    return cache\nend", r'''
local d=setmetatable({panel_open=true,[1]=true,dimen={w=1024,h=758},page=1,settings_open=false},{__index=DigitalClock})
local b=buffer()
local c=d:_paintDisplay(b,0,0)
local _,_,text=newPainter(b,0,0,1024,758,c)
text("0",0,0,200,300,200,true)
assert(c.count==1 and live==1)
d.page=2; assert(d:_paintDisplay(b,0,0)==c and c.count==1 and live==1)
d.page=3; assert(d:_paintDisplay(b,0,0)==c and c.count==0 and live==0 and c.slot_mode)
local _,_,text=newPainter(b,0,0,1024,758,c)
text("foo",10,20,100,40,20,true)
assert(c.count==1 and live==1)
d.page=4; assert(d:_paintDisplay(b,0,0)==c and c.count==0 and live==0)
d.settings_open=true; assert(d:_paintDisplay(b,0,0)==c and c.slot_mode)
local _,_,text=newPainter(b,0,0,1024,758,c)
text("on",10,20,100,40,20,true)
d.dimen={w=758,h=560}
local c2=d:_paintDisplay(b,0,0)
assert(c2~=c and c2.count==0 and live==0)
d:_clearPainterCache();assert(live==0)
print("OK layout switching, bounded cache reset and resolution changes")
''']
# Lua 5.3/5.1-compatible unpack for deterministic host tests.
script="local unpack=unpack or table.unpack\n"+"\n".join(parts)
runner=next(shutil.which(s) for s in ("luajit","texlua","lua") if shutil.which(s))
with tempfile.TemporaryDirectory() as tmp:
    p=Path(tmp)/"test.lua";p.write_text(script)
    subprocess.run([runner,str(p)],check=True,timeout=30)
assert "cache.layout~=layout" in new
assert 'local slot_mode=self.settings_open or self.page==3 or self.page==4' in new
assert "self.visual_stats={started=os.time()" in new

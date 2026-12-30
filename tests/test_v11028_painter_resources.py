"""Current renderer: civil-day memo, bounded BB8 ownership and exact shade/geometry.
Uses simulated allocations and draw commands; not a hardware RAM or speed test.
"""
from pathlib import Path
import re, shutil, subprocess, tempfile
src=(Path(__file__).resolve().parents[1]/"ksd-main.lua").read_text()
def fn(name,local=False):
    prefix="local function " if local else "function DigitalClock:"
    m=re.search(r"^"+re.escape(prefix+name)+r"\([^\n]*\)\n.*?^end[ \t]*$",src,re.M|re.S)
    assert m,name
    return m.group()

lua=r'''
local DigitalClock={}
local nativeDate,nativeTime=os.date,os.time
local epoch=nativeTime{year=2026,month=12,day=30,hour=12}
local holiday_calls=0
os.date=function(fmt,t) return nativeDate(fmt,t or epoch) end
''' + src[src.index("local HOLIDAYS ="):src.index("-- Executed only in a child process")] + r'''
local previousHoliday=holidayName
holidayName=function(now) holiday_calls=holiday_calls+1;return previousHoliday(now) end
''' + fn("_getDateString") + "\n" + fn("_clearPainterCache") + r'''
local d=setmetatable({}, {__index=DigitalClock})
local function expected()
    local n=os.date("*t")
    local h=previousHoliday(n)
    return string.format("%s, %d de %s de %d",WEEKDAYS[n.wday],n.day,MONTHS[n.month],n.year)
        ..(h and "\nFeriado: "..h or ""),h and "holiday" or "calendar"
end
local function checkDate()
    local a,b=d:_getDateString();local x,y=expected()
    assert(a==x and b==y,"date or holiday changed")
end
for _=1,1800 do checkDate() end
assert(holiday_calls==1,"date recalculated on unchanged civil day: "..holiday_calls)
for _,date in ipairs({{2026,12,31},{2027,1,1},{2027,3,26},{2027,3,27},{2028,2,29},{2026,12,25},{2026,12,24}}) do
    epoch=nativeTime{year=date[1],month=date[2],day=date[3],hour=12}
    checkDate();checkDate()
end
assert(holiday_calls==8)
d:_clearPainterCache();assert(d.visual_date_cache==nil);checkDate();assert(holiday_calls==9)
print("OK: 1800 same-day labels -> 1 holiday computation, year/leap/holiday/rollback and teardown")

local created,live,peak,freed,colors=0,0,0,0,0
local failPaint,failAlloc=false,false
local Blitbuffer={COLOR_WHITE=255,COLOR_BLACK=0,COLOR_GRAY=128,COLOR_GRAY_E=238,TYPE_BB8=1}
Blitbuffer.Color8=function(v) colors=colors+1;return v end
function Blitbuffer.new(w,h,kind)
    assert(kind==1 and w>0 and h>0)
    if failAlloc then error("allocation failure") end
    created=created+1;live=live+1;peak=math.max(peak,live)
    local buf={w=w,h=h,rects={}}
    function buf:fill(c) assert(not self.freed and c==255) end
    function buf:paintRect(x,y,w,h,c)
        if failPaint then error("paint failure") end
        assert(not self.freed and x>=0 and y>=0 and x+w<=self.w and y+h<=self.h)
        self.rects[#self.rects+1]=table.concat({x,y,w,h,c},",")
    end
    function buf:free() assert(not self.freed,"double free");self.freed=true;live=live-1;freed=freed+1 end
    return buf
end
''' + fn("panelGray",True) + "\n" + src[src.index("local FESTIVE_ART={"):src.index("function DigitalClock:_paintDisplay")] + r'''
local buf={}
function buf:blitFrom(strip,x,y,sx,sy,w,h)
    assert(not strip.freed and sx==0 and sy==0 and w==strip.w and h==strip.h)
    self.last=strip;self.x=x;self.y=y
end
local function equal(a,b)
    assert(#a==#b,"draw count")
    for i=1,#a do assert(a[i]==b[i],"draw mismatch at "..i) end
end
local function packed(id,phase)
    return (ADDITIONAL_FESTIVE_ART[id] or (id=="reveillon" and NEW_YEAR_ART or FESTIVE_ART))[phase]
end
local function count(t) local n=0;for _ in pairs(t or {}) do n=n+1 end;return n end
local function expectedRects(p,w,h,x,y)
    local sx,sy=w/1024,h/758
    local bx,by=math.floor(x*sx),math.floor(y*sy)
    local out={}
    festiveSpans(p,function(rx,ry,rw,shade)
        local x0,y0=math.floor((x+rx)*sx)-bx,math.floor((y+ry)*sy)-by
        local x1,y1=math.floor((x+rx+rw)*sx)-bx,math.floor((y+ry+1)*sy)-by
        if x1>x0 and y1>y0 then out[#out+1]=table.concat({x0,y0,x1-x0,y1-y0,shade*17},",") end
    end)
    return out
end
local ids={"natalino","reveillon"};for id in pairs(ADDITIONAL_FESTIVE_ART) do ids[#ids+1]=id end
assert(#ids==19)
local cache={texts={}}
d.visual_painter_cache=cache
local function noFallback() error("unexpected fallback") end
local totalArtColors,totalArtRecords=0,0
for _,wh in ipairs({{1024,758},{758,560},{768,576},{1280,960}}) do
    for _,id in ipairs(ids) do
        for phase=0,1 do
            local before=colors
            paintFestiveArt(buf,7,9,wh[1],wh[2],cache,phase,noFallback,id)
            equal(buf.last.rects,expectedRects(packed(id,phase),wh[1],wh[2],0,0))
            totalArtColors=totalArtColors+colors-before
            totalArtRecords=totalArtRecords+#packed(id,phase)/6
            assert(colors-before<=16 and count(cache.festive_art)<=2 and live<=2)
            local n=created;before=colors
            paintFestiveArt(buf,7,9,wh[1],wh[2],cache,phase,noFallback,id)
            assert(created==n and colors==before,"warm art rebuilt")
        end
    end
end
assert(peak==2 and created==152)
d:_clearPainterCache();assert(live==0 and created==freed)
-- Miniature raster parity and palette work, including fractional positions.
local miniRecords,miniColors=0,0
for _,wh in ipairs({{1024,758},{758,560},{768,576},{1280,960}}) do
    for _,id in ipairs(ids) do
        cache={texts={}};d.visual_painter_cache=cache
        local before=colors
        paintFestiveMini(id,49,202,noFallback,buf,7,9,wh[1],wh[2],cache)
        equal(buf.last.rects,expectedRects(FESTIVE_MINI[id],wh[1],wh[2],49,202))
        miniColors=miniColors+colors-before
        miniRecords=miniRecords+#FESTIVE_MINI[id]/6
        assert(colors-before<=16)
        local n=created;before=colors
        paintFestiveMini(id,49,202,noFallback,buf,7,9,wh[1],wh[2],cache)
        assert(created==n and colors==before)
        d:_clearPainterCache();assert(live==0 and created==freed)
    end
end
-- Allocation and paint failure: exact fallback; no repeated allocations in
-- same cache scope, obsolete failure flag reset for next theme, no leaks.
for _,mode in ipairs({"alloc","paint","unsupported"}) do
    cache={texts={}};d.visual_painter_cache=cache
    local original=Blitbuffer.new
    failAlloc=mode=="alloc";failPaint=mode=="paint"
    if mode=="unsupported" then Blitbuffer.new=nil end
    local rows={}
    local function draw(x,y,w,h,c) rows[#rows+1]=table.concat({x,y,w,h,c},",") end
    local before=colors
    paintFestiveArt(buf,0,0,1024,758,cache,0,draw,"natalino")
    equal(rows,expectedRects(packed("natalino",0),1024,758,0,0))
    assert(live==0 and colors-before<=32)
    rows={}
    paintFestiveMini("natalino",0,0,draw,buf,0,0,1024,758,cache)
    equal(rows,expectedRects(FESTIVE_MINI.natalino,1024,758,0,0))
    assert(live==0)
    Blitbuffer.new=original;failAlloc=false;failPaint=false
    if mode~="unsupported" then
        local n=created;rows={}
        paintFestiveArt(buf,0,0,1024,758,cache,1,draw,"natalino")
        assert(created==n and live==0)
    end
    paintFestiveArt(buf,0,0,1024,758,cache,0,noFallback,"reveillon")
    assert(live==1)
    d:_clearPainterCache();assert(live==0 and created==freed)
end
print("OK: 152 cold strips, warm reuse, 2-live maximum; all 76 miniatures; exact fallback & release")
print(string.format("Art: %d palette conversions for %d records; minis: %d conversions for %d records",
    totalArtColors,totalArtRecords,miniColors,miniRecords))
'''
runner=next(shutil.which(x) for x in ("luajit","texlua","lua") if shutil.which(x))
with tempfile.TemporaryDirectory() as tmp:
    f=Path(tmp)/"test.lua";f.write_text(lua)
    subprocess.run([runner,str(f)],check=True,timeout=45)

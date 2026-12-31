"""Current icon atlas: independent exact area oracle, native/portable parity and cache bounds."""
from pathlib import Path
import re, shutil, subprocess, tempfile, math
src=(Path(__file__).resolve().parents[1]/"ksd-main.lua").read_text()
def fn(name,local=True):
    prefix="local function " if local else "function DigitalClock:"
    m=re.search(r"^"+re.escape(prefix+name)+r"\([^\n]*\)\n.*?^end[ \t]*$",src,re.M|re.S)
    assert m,name
    return m.group()
section=src[src.index("local ICONS ="):src.index("local function weatherIcon")]
atlas=dict(re.findall(r'^\s+(\w+) = "([0-9a-f]+)",$',section,re.M))
legacy=set(re.findall(r'^\s*(\w+)\s*=\s*\{[\d,]+\},?',section.split("local VECTOR_ICONS")[0],re.M))
assert set(atlas)==legacy and len(atlas)==32
def source_mask(hexdata):
    raw=bytes.fromhex(hexdata);a=[[0]*192 for _ in range(192)]
    assert raw and len(raw)%3==0
    for x,y,n in zip(raw[::3],raw[1::3],raw[2::3]):
        assert x>0 and y>0 and x+n<192 and y<191 and n>0
        assert not any(a[y][x:x+n])
        a[y][x:x+n]=[1]*n
    return a
def oracle(a,w,h):
    # Continuous integral of the independent binary source pixels.
    sat=[[0]*193]
    for row in a:
        prev=sat[-1];total=0;out=[0]
        for i,v in enumerate(row):
            total+=v;out.append(total+prev[i+1])
        sat.append(out)
    def F(x,y):
        qx,rx=divmod(x*192,w);qy,ry=divmod(y*192,h)
        v=sat[qy][qx]*w*h
        if rx:v+=rx*h*(sat[qy][qx+1]-sat[qy][qx])
        if ry:v+=ry*w*(sat[qy+1][qx]-sat[qy][qx])
        if rx and ry:v+=rx*ry*a[qy][qx]
        return v
    out=bytearray()
    previous=[F(x,0) for x in range(w+1)]
    for y in range(1,h+1):
        current=[F(x,y) for x in range(w+1)]
        for x in range(w):
            area=current[x+1]-current[x]-previous[x+1]+previous[x]
            assert 0<=area<=192**2
            out.append((area*15+192**2//2)//(192**2))
        previous=current
    assert max(out)>=11 and any(0<v<15 for v in out), (max(out),w,h)
    return out
dimens=[(1024,758),(758,560),(768,576),(1280,960)]
spec=[];expected=bytearray()
# Exercise fractional placement, small and large icons, all physical resolutions.
for W,H in dimens:
    for n in sorted(atlas):
        a=source_mask(atlas[n])
        for size in (25,107):
            x,y=8.5,9.25
            w=math.floor((x+size)*W/1024)-math.floor(x*W/1024)
            h=math.floor((y+size)*H/758)-math.floor(y*H/758)
            try: expected.extend(oracle(a,w,h))
            except AssertionError as e:raise AssertionError((n, W,H, size,e))
            spec.append((W,H,n,size,w,h))
lua=r'''
local DigitalClock={}
local live,created,freed,colors=0,0,0,0
local failAlloc,failPaint,failBlit=false,false,false
local Blitbuffer={COLOR_WHITE=255,COLOR_BLACK=0,TYPE_BB8=1}
Blitbuffer.Color8=function(v) colors=colors+1;assert(v%17==0);return v end
function Blitbuffer.new(w,h,kind)
    assert(kind==1 and w>0 and h>0)
    if failAlloc then error("allocation failure") end
    live=live+1;created=created+1
    local b={w=w,h=h,pixels={}}
    function b:fill(c) assert(not self.freed);self.bg=c end
    function b:paintRect(x,y,w,h,c)
        if failPaint then error("paint failure") end
        assert(not self.freed and x>=0 and y>=0 and x+w<=self.w and y+h<=self.h)
        for yy=y,y+h-1 do for xx=x,x+w-1 do self.pixels[yy*self.w+xx]=c end end
    end
    function b:free() assert(not self.freed,"double free");self.freed=true;live=live-1;freed=freed+1 end
    return b
end
''' + section + "\n" + fn("panelPainter") + "\n" + fn("_clearPainterCache",False)+ r'''
local function cache()return {texts={},corners={},outlines={},count=0,tick=0} end
local function clear(c)
    local d=setmetatable({visual_painter_cache=c},{__index=DigitalClock})
    d:_clearPainterCache();assert(not d.visual_painter_cache and live==0)
end
local function compare(pixels,w,h,expected,bg,fg)
    for i=0,w*h-1 do
        local n=expected:byte(i+1)
        local want=math.floor((bg*(15-n)+fg*n)/15+0.5)*17
        assert((pixels[i] or bg*17)==want,"coverage mismatch at "..i)
    end
end
local cases={''' + ",".join("{%d,%d,%r,%d,%d,%d}"%v for v in spec) + r'''}
local reference=assert(io.open(arg[1],"rb"))
local c,priorW,priorH=cache()
local bb={blits=0}
function bb:blitFrom(b,x,y,sx,sy,w,h)
    if failBlit then error("blit failure") end
    assert(not b.freed and sx==0 and sy==0 and b.w==w and b.h==h)
    self.last=b;self.blits=self.blits+1;self.x=x;self.y=y
end
function bb:paintRect()error("unexpected fallback")end
local total=0
for _,case in ipairs(cases) do
    local W,H,name,size,w,h=unpack(case)
    if W~=priorW or H~=priorH then clear(c);c=cache();priorW,priorH=W,H end
    local _,_,_,icon=panelPainter(bb,3,4,W,H,c)
    local before=bb.blits
    icon(name,8.5,9.25,size)
    assert(bb.x==3+math.floor(8.5*W/1024) and bb.y==4+math.floor(9.25*H/758))
    assert(bb.blits==before+1 and bb.last.bg==255)
    local data=assert(reference:read(w*h));assert(#data==w*h)
    compare(bb.last.pixels,w,h,data,15,0)
    local n,cc=created,colors
    icon(name,8.5,9.25,size)
    assert(created==n and colors==cc and bb.blits==before+2,"warm repaint rebuilt asset")
    assert(c.icons.count<=24 and c.icons.bytes<=192*1024 and live<=24)
    total=total+1
end
assert(reference:read(1)==nil);reference:close()
clear(c)
print("OK: "..total.." exact icon/resolution/size masks vs independent area oracle; warm path one blit")
-- Portable path, distinct background and ink states, allocation/paint/blit failure.
for _,failure in ipairs({"no native","allocation","paint","blit"}) do
    local c=cache()
    local dst={pixels={}}
    function dst:paintRect(x,y,w,h,color)
        assert(x>=10 and y>=12 and x+w<=63 and y+h<=65)
        for yy=y,y+h-1 do for xx=x,x+w-1 do self.pixels[(yy-12)*53+xx-10]=color end end
    end
    if failure~="no native" then dst.blitFrom=bb.blitFrom end
    failAlloc=failure=="allocation";failPaint=failure=="paint";failBlit=failure=="blit"
    local _,_,_,icon=panelPainter(dst,0,0,1024,758,c)
    local raw=rasterIcon(VECTOR_ICONS.power,53,53)
    local expect={}
    for i=0,53*53-1 do expect[i]=0 end
    for i=1,#raw,4 do
        local x,y,n,v=raw:byte(i,i+3)
        for xx=x,x+n-1 do expect[y*53+xx]=v end
    end
    local parts={}
    for i=0,53*53-1 do parts[#parts+1]=string.char(expect[i]) end
    local data=table.concat(parts)
    icon("power",10,12,53,false,6,nil,14)
    compare(dst.pixels,53,53,data,14,6)
    assert(live==0 and c.icons.count==1)
    dst.pixels={};icon("power",10,12,53,true,nil,nil,0)
    compare(dst.pixels,53,53,data,0,15)
    clear(c)
    failAlloc,failPaint,failBlit=false,false,false
end
assert(created==freed)
print("OK: disabled/inverted/pale backgrounds, portable fallback, native failure, LRU, teardown")
'''
runner=next(shutil.which(n) for n in ("luajit","texlua","lua") if shutil.which(n))
with tempfile.TemporaryDirectory() as tmp:
    tmp=Path(tmp); (tmp/"expected.bin").write_bytes(expected);(tmp/"icons.lua").write_text(lua)
    subprocess.run([runner,str(tmp/"icons.lua"),str(tmp/"expected.bin")],check=True,timeout=65)

# Full current painter: verify the fast-path tile does not cover a preceding
# non-background rectangle or text in the actual screen layouts, including
# night inversion, alerts, menus and missing data. Font metrics are simulated.
p=Path(__file__).parent
h=(p/"test_v11012_settings_preview.py").read_text()
h=h.replace('re.search(r"^local CLOCK_CARD=.+$",src,re.M).group(),','re.search(r"^local CLOCK_CARD=.+$",src,re.M).group(),re.search(r"^local FESTIVE_CARD=.+$",src,re.M).group(),')
h=h.replace('fn(src,"_paintDisplay",False),fn(src,"_paintMagicControls",False),fn(src,"onPanelTap",False)','section("local FESTIVE_ART={","function DigitalClock:_paintDisplay"),fn(src,"_paintDisplay",False),fn(src,"_paintMagicControls",False),fn(src,"onPanelTap",False)')
h=h.replace('local roundCalls={}\npanelPainter=function(...)','''local roundCalls={}
local insideIcon=false
local allocations,liveIcons,blits,bad=0,0,0,nil
Blitbuffer.TYPE_BB8=1
function Blitbuffer.new(w,h,kind)
    if not insideIcon then error("not an icon") end
    allocations=allocations+1;liveIcons=liveIcons+1
    local b={w=w,h=h}
    function b:fill(c) self.bg=c end
    function b:paintRect(x,y,w,h,c) assert(x>=0 and y>=0 and x+w<=self.w and y+h<=self.h) end
    function b:free() assert(not self.freed);self.freed=true;liveIcons=liveIcons-1 end
    return b
end
panelPainter=function(...)''')
h=h.replace('return rect,frame,text,icon,dot,function(x,y,w,h,r,b)','''return rect,frame,text,function(...)
        insideIcon=true;icon(...);insideIcon=false
    end,dot,function(x,y,w,h,r,b)''')
h=h.replace('function bb:invertRect(x,y,w,h)', '''function bb:blitFrom(b,x,y,sx,sy,w,h)
        assert(insideIcon and not b.freed and b.w==w and b.h==h and sx==0 and sy==0)
        blits=blits+1
        local pix={}
        for yy=0,h-1 do for xx=0,w-1 do pix[yy*w+xx]=255 end end
        for _,r in ipairs(self.calls) do
            local k,rx,ry,rw,rh,color=r:match("^([^\\t]+)\\t([^\\t]+)\\t([^\\t]+)\\t([^\\t]+)\\t([^\\t]+)\\t([^\\t]+)")
            rx,ry,rw,rh,color=tonumber(rx),tonumber(ry),tonumber(rw),tonumber(rh),tonumber(color)
            if k=="R" or k=="T" then
                local left,right=math.max(x,rx),math.min(x+w,rx+rw)
                local top,bottom=math.max(y,ry),math.min(y+h,ry+rh)
                if left<right and top<bottom then
                    for yy=top,bottom-1 do for xx=left,right-1 do pix[(yy-y)*w+xx-x]=color end end
                end
            end
        end
        for i=0,w*h-1 do if pix[i]~=b.bg then
            bad=table.concat({x,y,w,h,b.bg,pix[i],i},",");error("nonuniform tile "..bad)
        end end
        self:record("I",x,y,w,h,b.bg)
    end
    function bb:invertRect(x,y,w,h)''')
start=h.index('for _,wh in ipairs({{1024,758}')
end=h.index("runner=next(",start)
h=h[:start]+r"""
for _,wh in ipairs({{1024,758},{758,560},{768,576},{1280,960}}) do
    local d=make(wh[1],wh[2])
    for _,theme in ipairs({"classic","editorial","reveillon"}) do
        d.preview.theme=theme
        for _,night in ipairs({false,true}) do
            for _,alert in ipairs({false,true}) do
                d.hasAlert=alert
                for page=1,7 do
                    cfg(d,page);d.settings_menu=nil;d.wol_menu_open=false
                    render(d,night,false)
                    assert(not bad,bad)
                    if page==5 and theme~="editorial" then
                        d.wol_menu_open=true;render(d,night,false);assert(not bad,bad)
                    elseif page==6 and theme~="editorial" then
                        for _,menu in ipairs({"system","climate"}) do
                            d.settings_menu=menu;render(d,night,false);assert(not bad,bad)
                        end
                    end
                end
            end
        end
    end
    d:_clearPainterCache();assert(liveIcons==0 and active==0)
end
assert(blits>500)
print("OK: native icon tiles cover only uniform background across current layouts; day/night, alerts and submenus; "..blits.." blits")
''']
"""+h[end:]
exec(compile(h,str(p/"test_v11012_settings_preview.py"),"exec"),{"__file__":str(p/"test_v11012_settings_preview.py")})

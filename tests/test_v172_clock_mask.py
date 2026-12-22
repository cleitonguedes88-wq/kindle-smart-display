"""Check the real Lua clock arc compiler without KOReader or hardware."""
import math
import re
import shutil
import subprocess
import tempfile
from pathlib import Path

root = Path(__file__).resolve().parents[1]
source = (root / "ksd-main-v172.lua").read_text()
runner = next((shutil.which(name) for name in ("luajit","texlua","lua") if shutil.which(name)), None)
assert runner, "Lua interpreter required"

def extract(name):
    match = re.search(r"^local function "+name+r"\([^\n]*\)\n.*?^end[ \t]*$", source, re.M|re.S)
    assert match, name
    return match.group(0)

layout = re.search(r"^local CLOCK_CARD=.+$", source, re.M).group(0)
lua = "\n".join((layout,extract("clockArcQuietSpan"),extract("compileClockArcs"),r'''
local w,h=tonumber(arg[1]),tonumber(arg[2])
local runs=compileClockArcs(w,h,arg[3]=="1")
for _,r in ipairs(runs) do
    print(table.concat({r.x,r.y,r.w,r.h,r.level},","))
end
'''))

# Independent reference raster: original seven arcs with leftmost precedence.
# Physical pixels are assigned to source scanlines using the same documented
# floor mapping; protected pixels separately derived from the unchanged grid.
def expected(w,h,include_white):
    sx,sy=w/1024,h/758
    base=bytearray([15])*(w*h)
    mask=bytearray(w*h)
    for y in range(100,540):
        top,bottom=math.floor(y*sy),math.floor((y+1)*sy)
        j=y-100
        dy=165-j-.5 if j<165 else j-(440-165)+.5 if j>=440-165 else 0
        d=165-math.sqrt(max(0,165*165-dy*dy))
        covered=0
        for i in range(7):
            left0=math.floor((58+i*100+d)*sx)
            right=math.floor((58+i*100+d+342-2*d)*sx)
            left=max(left0,covered)
            if right>left0:
                covered=max(covered,right)
            level=min(15,14-i//2+j//90)
            if right>left and (level<15 or include_white):
                for py in range(top,bottom):
                    base[py*w+left:py*w+right]=bytes([level])*(right-left)
        if 226<=y<532:
            q=y-226
            dy=42-q-.5 if q<42 else q-264+.5 if q>=264 else 0
            inset=42-math.sqrt(max(0,42*42-dy*dy))
            left,right=math.floor((56+inset)*sx),math.floor((967-inset)*sx)
            for py in range(top,bottom):
                mask[py*w+left:py*w+right]=bytes([1])*(right-left)
    return base,mask

with tempfile.TemporaryDirectory() as tmp:
    script=Path(tmp)/"mask.lua"
    script.write_text(lua)
    for w,h in [(1024,758),(768,576),(758,560),(1280,960)]:
        for fallback in (False,True):
            stdout=subprocess.check_output([runner,str(script),str(w),str(h),str(int(fallback))],text=True,timeout=15)
            runs=[tuple(map(int,line.split(","))) for line in stdout.splitlines()]
            actual=bytearray([15])*(w*h)
            covered=bytearray(w*h)
            for x,y,rw,rh,level in runs:
                assert rw>0 and rh>0 and 0<=x<x+rw<=w and 0<=y<y+rh<=h
                assert 0<=level<=15
                for py in range(y,y+rh):
                    left,right=py*w+x,py*w+x+rw
                    assert not any(covered[left:right]), "overlapping cached runs"
                    covered[left:right]=bytes([1])*rw
                    actual[left:right]=bytes([level])*rw
            old,mask=expected(w,h,fallback)
            assert any(value<15 and m for value,m in zip(old,mask)), "test must detect old overlap"
            assert any(value<15 for value in actual), "decorative arcs must survive"
            for a,b,m,c in zip(actual,old,mask,covered):
                if m:
                    assert a==15 and c==0, "arc entered clock zone"
                    assert 15-a==0, "night inversion background not uniform"
                else:
                    assert a==b, "decoration changed outside quiet zone"
            # Colon is part of the quiet zone, as are all card interiors.
            for x,y in ((512,337),(512,408),(159,380),(373,380),(649,380),(863,380)):
                assert actual[math.floor(y*h/758)*w+math.floor(x*w/1024)]==15
            print(f"OK {w}x{h} fallback={fallback}: {len(runs)} cached runs; protected row clear; outside unchanged.")
            if (w,h)==(1024,758) and not fallback:
                # Optional raw rasters for visual review, no image libraries needed.
                for name,pixels in (("before",old),("after",actual)):
                    (Path("/tmp")/f"ksd-v172-{name}.pgm").write_bytes(f"P5\n{w} {h}\n255\n".encode()+bytes(v*17 for v in pixels))
assert 'outline(xx,CLOCK_CARD.y,CLOCK_CARD.w,CLOCK_CARD.h,CLOCK_CARD.r,3,black)' in source
assert 'bb:invertRect(x,y,self.dimen.w,self.dimen.h)' in source
print("OK: card border geometry and uniform night inversion preserved.")

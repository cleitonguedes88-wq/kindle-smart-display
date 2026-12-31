"""Generate the original KSD outline icon atlas from normalized vector shapes.

No downloaded art or fonts. The binary masks are supersampled at 6x, then
area-filtered at the Kindle's actual target pixel size by the Lua painter.
"""
import argparse,math,re
from pathlib import Path
from PIL import Image, ImageDraw
S=6; N=32*S
icons={}
def start(name):
    global im,d
    im=Image.new('1',(N,N));d=ImageDraw.Draw(im);icons[name]=im
def pt(x,y):return (round(x*S-.5),round(y*S-.5))
def poly(points,fill=1):d.polygon([pt(*p) for p in points],fill=fill)
def disk(x,y,r,fill=1):d.ellipse((pt(x-r,y-r),pt(x+r,y+r)),fill=fill)
def line(points,width=2,closed=False):
    if closed:points=points+[points[0]]
    # Round joins and caps using the same geometric width.
    for a,b in zip(points,points[1:]):
        dx,dy=b[0]-a[0],b[1]-a[1];n=math.hypot(dx,dy)
        if not n:continue
        k=width/2/n;vx,vy=-dy*k,dx*k
        poly([(a[0]+vx,a[1]+vy),(b[0]+vx,b[1]+vy),(b[0]-vx,b[1]-vy),(a[0]-vx,a[1]-vy)])
    for x,y in points:disk(x,y,width/2)
def path(s,width=2):
    toks=re.findall(r'[MLCQZ]|-?\d+(?:\.\d+)?',s);i=0;points=[];p=(0,0)
    while i<len(toks):
        cmd=toks[i];i+=1
        if cmd=='M':
            if points:line(points,width)
            p=tuple(map(float,toks[i:i+2]));i+=2;points=[p]
        elif cmd=='L':
            p=tuple(map(float,toks[i:i+2]));i+=2;points.append(p)
        elif cmd in ('C','Q'):
            q=tuple(map(float,toks[i:i+2]));i+=2
            r=tuple(map(float,toks[i:i+2]));i+=2
            if cmd=='C':end=tuple(map(float,toks[i:i+2]));i+=2
            else:end=r
            for j in range(1,25):
                t=j/24;u=1-t
                points.append(tuple(u**3*p[k]+3*u*u*t*q[k]+3*u*t*t*r[k]+t**3*end[k] if cmd=='C' else u*u*p[k]+2*u*t*q[k]+t*t*end[k] for k in range(2)))
            p=end
        elif cmd=='Z':
            line(points,width,True);points=[]
        else:raise ValueError(cmd)
    if points:line(points,width)
def arc(cx,cy,r,a,b,w=2):
    line([(cx+r*math.cos(math.radians(a+(b-a)*i/96)),cy+r*math.sin(math.radians(a+(b-a)*i/96))) for i in range(97)],w)
def ring(cx,cy,r,w=2):
    disk(cx,cy,r+w/2);disk(cx,cy,r-w/2,0)
def rect(x,y,w,h,r=1.5,stroke=2):
    d.rounded_rectangle((pt(x,y),pt(x+w,y+h)),radius=round(r*S),outline=1,width=round(stroke*S))
def sun(cx=16,cy=16,r=7.4,ray=14,w=2):
    ring(cx,cy,r,w)
    for n in range(8):
        a=n*math.pi/4;line([(cx+(r+3.4)*math.cos(a),cy+(r+3.4)*math.sin(a)),(cx+ray*math.cos(a),cy+ray*math.sin(a))],w)
def cloud(dy=0,w=2):
    # Same shape as the owner-approved preview, with optional weather offset.
    coords='M 9 15 C 9 11 12 9 15 9 C 19.5 9 21 12.5 21.5 15 C 26 12 29 16.5 29 20 C 29 23 27 25 24 25 L 9 25 C 5.5 25 3.5 22.5 4 20 C 4 17 6 15 9 15 Z'
    t=re.findall(r'[MLCQZ]|-?\d+(?:\.\d+)?',coords);n=0
    for i,v in enumerate(t):
        if v.isalpha():n=0
        else:
            if n%2:t[i]=str(float(v)+dy)
            n+=1
    path(' '.join(t),w)
def gear():
    # Eight teeth, symmetric on both axes, open center.
    p=[]
    for k in range(8):
        for a,r in ((-22.5,11.4),(-13,11.4),(-13,14.3),(13,14.3),(13,11.4),(22.5,11.4)):
            t=math.radians(k*45+a);p.append((16+r*math.cos(t),16+r*math.sin(t)))
    line(p,1.9,True);ring(16,16,5,2)
def datebase():
    rect(4,6,24,23,2);line([(4,14),(28,14)]);line([(10,3),(10,10)]);line([(22,3),(22,10)])
def star(cx,cy,r):
    return [(cx+(r if i%2==0 else r*.45)*math.sin(i*math.pi/5),cy-(r if i%2==0 else r*.45)*math.cos(i*math.pi/5)) for i in range(10)]
start('ksd_wol_gear');gear()
start('ksd_refresh');arc(15.5,16,11.3,10,315);line([(26.5,3),(26.5,12.8),(16.8,12.8)])
start('ksd_bulb');path('M 10 20 C 10 16 6 15 6 10 C 6 -1 26 -1 26 10 C 26 15 22 16 22 20 L 22 23 L 10 23 Z');line([(11,26),(21,26)]);line([(14,29),(18,29)])
start('ksd_group');line([(14,10),(7,20)]);line([(18,10),(25,20)]);line([(10,23),(22,23)]);ring(16,6,4);ring(5.8,23,4);ring(26.2,23,4)
start('ksd_grid')
for x in (4,20):
    for y in (4,20):rect(x,y,8,8,1)
start('ksd_bed');path('M 5 17 L 5 8 L 27 8 L 27 17 M 3 28 L 3 17 L 29 17 L 29 28 M 3 22 L 29 22');rect(8,11,6,6,1,1.6);rect(18,11,6,6,1,1.6)
start('ksd_chevron');line([(6,20),(16,10),(26,20)],2.6)
start('power');line([(16,3),(16,16)]);arc(16,17,13,-55,235)
start('strip');path('M 5 16 L 5 8 C 5 1 27 1 27 8 L 27 17 C 27 24 11 28 3 28 L 3 20 C 12 20 21 15 21 12 M 5 8 C 5 15 27 15 27 8');line([(8,23),(11,23)],1.8);line([(15,21),(18,21)],1.8);line([(22,18),(24,18)],1.8)
start('lotus');path('M 16 24 C 5 20 10 9 16 3 C 22 9 27 20 16 24 C 6 25 2 18 3 11 C 10 10 15 16 16 24 C 17 16 22 10 29 11 C 30 18 26 25 16 24 Z');line([(10,27),(22,27)])
start('book');path('M 16 8 Q 9 2 2 6 L 2 25 Q 10 23 16 29 Q 22 23 30 25 L 30 6 Q 23 2 16 8 L 16 29')
start('film');rect(3,12,26,16,2);path('M 3 12 L 2.5 6 L 27 2.5 L 29 8 L 3 12 M 9 5 L 13 10 M 19 4 L 23 9');line([(13,16),(13,24),(20,20),(13,16)])
start('moon');path('M 19 3 C 5 0 0 18 8 26 C 15 33 27 27 29 21 C 17 25 11 12 19 3 Z')
start('pin');path('M 16 29 C 13 24 5 17 5 11 C 5 -1 27 -1 27 11 C 27 17 19 24 16 29 Z');ring(16,12,4)
start('drop');path('M 16 3 C 11 12 5 17 5 22 C 5 31.5 27 31.5 27 22 C 27 17 21 12 16 3 Z')
start('wind');path('M 2 10 L 22 10 C 29 10 29 3 24 3 M 2 17 L 27 17 C 30.5 17 30.5 24 27 24 M 2 24 L 16 24 C 20 24 20 29 16 29')
start('thermo');path('M 12 19 L 12 6 C 12 1 20 1 20 6 L 20 19 C 27 24 23 30 16 30 C 9 30 5 24 12 19 Z');line([(16,10),(16,23)]);disk(16,24,3)
start('wifi')
for r in (18,11,5):arc(16,23,r,225,315,2.2)
disk(16,27,1.8)
start('leaf');path('M 4 28 C 4 8 12 3 28 3 C 28 20 20 28 4 28 Z M 4 28 L 22 10')
start('clock');ring(16,16,13);line([(16,8),(16,16),(23,20)])
start('alert');path('M 16 3 L 30 27 L 2 27 Z');line([(16,11),(16,19)],2.5);disk(16,23,1.3)
start('gear');gear()
start('sun');sun()
start('partly')
# Sun partly hidden by a white cloud. All clearing is in the source mask.
ring(20,11.5,5.5,1.8)
for a in (-135,-90,-45,0,45):
    t=math.radians(a);line([(20+7.5*math.cos(t),11.5+7.5*math.sin(t)),(20+9.5*math.cos(t),11.5+9.5*math.sin(t))],1.8)
# Cloud interior occludes the sun before outline.
poly([(3,21),(6,17),(9,16),(11,12),(16,11),(21,15),(26,15),(30,20),(29,26),(5,26)],0)
path('M 9 17 C 9 11 17 10 20 16 C 25 12 30 17 30 22 C 30 26 27 28 23 28 L 9 28 C 1 28 1 18 9 17 Z')
start('cloud');cloud()
start('fog');cloud(-5);line([(6,24),(28,24)],1.7);line([(4,28),(26,28)],1.7)
start('rain');cloud(-5)
for x in (9,17,25):line([(x,23),(x-3,29)],1.8)
start('snow');cloud(-5)
for x in (8,16,24):
    for a in (0,60,120):
        t=math.radians(a);dx,dy=2.6*math.cos(t),2.6*math.sin(t);line([(x-dx,26-dy),(x+dx,26+dy)],1.3)
start('storm');cloud(-5);path('M 17 22 L 12 26 L 18 26 L 14 29.8',2.1)
start('unknown');ring(16,16,12);path('M 11 11 C 11 5 22 5 22 12 C 22 16 16 16 16 21');disk(16,25,1.3)
start('calendar');datebase()
for x in (10,16,22):
    for y in (19,24):disk(x,y,1.2)
start('holiday');datebase();poly(star(16,22,5))
# Encode horizontal binary spans as printable hex, 3 bytes x,y,len.
def packed(im):
    out=bytearray()
    for y in range(N):
        x=0
        while x<N:
            if not im.getpixel((x,y)):x+=1;continue
            a=x
            while x<N and im.getpixel((x,y)):x+=1
            out.extend((a,y,x-a))
    return out.hex()
def generate(src):
    names=set(re.findall(r'^\s*(\w+)\s*=\s*\{[\d,]+\},?',src.split('local ICONS = {')[1].split('\n}',1)[0],re.M))
    assert names==set(icons),(names-set(icons),set(icons)-names)
    return 'local VECTOR_ICONS = {\n'+''.join('    '+name+' = "'+packed(icons[name])+'",\n' for name in sorted(icons))+'}\n'
if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--payload",type=Path,default=Path("ksd-main.lua"))
    parser.add_argument("--output",type=Path,help="Write Lua atlas to a separate file")
    args=parser.parse_args()
    src=args.payload.read_text()
    atlas=generate(src)
    if args.output:
        args.output.write_text(atlas)
    else:
        current=re.search(r"^local VECTOR_ICONS = \{\n.*?^\}\n",src,re.S|re.M)
        if not current or current.group()!=atlas:
            raise SystemExit("Embedded atlas differs from generated vector source")
        print("OK: all 32 generated masks match the embedded atlas")

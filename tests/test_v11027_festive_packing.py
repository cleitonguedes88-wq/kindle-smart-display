"""Losslessly compare every festive RLE record with the signed V1.10.26 art.

The digest is over keyed canonical records of the signed base (57 streams);
the actual Lua decoder emits the comparison data, including every phase and mini.
"""
from pathlib import Path
import hashlib, shutil, subprocess, tempfile
src=(Path(__file__).resolve().parents[1]/"ksd-main.lua").read_text()
start=src.index("local FESTIVE_ART={")
end=src.index("local function paintFestiveArt",start)
lua=src[start:end]+r'''
local streams={}
local function add(key,packed)
    assert(type(packed)=="string" and #packed%6==0 and not streams[key],key)
    streams[key]=packed
end
for phase,packed in pairs(FESTIVE_ART) do add("FESTIVE_ART/"..phase,packed) end
for phase,packed in pairs(NEW_YEAR_ART) do add("NEW_YEAR_ART/"..phase,packed) end
for id,frames in pairs(ADDITIONAL_FESTIVE_ART) do
    for phase,packed in pairs(frames) do add("ADDITIONAL_FESTIVE_ART/"..id.."/"..phase,packed) end
end
for id,packed in pairs(FESTIVE_MINI) do add("FESTIVE_MINI/"..id,packed) end
local keys={}
for key in pairs(streams) do keys[#keys+1]=key end
table.sort(keys)
assert(#keys==57)
local count,bytes,old=0,0,{}
for _,key in ipairs(keys) do
    local p=streams[key]
    local records={}
    festiveSpans(p,function(x,y,w,shade)
        records[#records+1]=string.format("%03x%02x%03x%x",x,y,w,shade)
        count=count+1
    end)
    bytes=bytes+#p
    old[key]=table.concat(records)
    io.write(key,"\t",old[key],"\n")
end
assert(count==65459 and bytes==392754)
local function previous(packed,draw)
    for i=1,#packed,9 do
        draw(tonumber(packed:sub(i,i+2),16),tonumber(packed:sub(i+3,i+4),16),
             tonumber(packed:sub(i+5,i+7),16),tonumber(packed:sub(i+8,i+8),16))
    end
end
local function bench(decoder,values)
    local sum=0
    local start=os.clock()
    local function add(x,y,w,shade)sum=sum+x+y+w+shade end
    for _=1,8 do for _,k in ipairs(keys) do decoder(values[k],add) end end
    return os.clock()-start,sum
end
local before,a=bench(previous,old)
local after,b=bench(festiveSpans,streams)
assert(a==b)
-- Report measured local CPU time, not an absolute or hardware timing threshold.
io.stderr:write(string.format("Decoder benchmark (%s): hex %.4fs; compact %.4fs; 523672 records\n",_VERSION,before,after))
'''
runner=next(shutil.which(x) for x in ("luajit","texlua","lua") if shutil.which(x))
with tempfile.TemporaryDirectory() as tmp:
    f=Path(tmp)/"test.lua";f.write_text(lua)
    r=subprocess.run([runner,str(f)],check=True,timeout=30,capture_output=True)
    assert hashlib.sha256(r.stdout).hexdigest()=="805a1fabeff4df847654e9c987744822fdf48d983188a5bcfe84c0c3df993583"
    print("OK: exact signed-base parity for every one of 65,459 records, 57 streams")
    print("Packed art: 589131 -> 392754 bytes; no resolution, tone or animation changes")
    print(r.stderr.decode().strip())

local floorMod=dofile("experiments/5b/local_floor.lua")
local core=dofile("experiments/5b/transaction_core.lua")
local A,B,C=string.rep("a",64),string.rep("b",64),string.rep("c",64)
local function reject(fn) assert(not pcall(fn),"unexpected acceptance") end
local function clone(s)local t={};for k,v in pairs(s)do t[k]=v end;return t end
local function make(raw)
    local d={raw=raw,exclusive=true,writes=0,s={highest=12,active=A,slot=0,backup=B},
        files={target=A,slotA=B,candidate=C}}
    local store={
        exclusive=function()return d.exclusive end,
        read=function()return d.raw end,
        put=function(raw)d.raw=raw;d.writes=d.writes+1;return true end
    }
    local floor=floorMod.new(store)
    local io={
        exclusive=store.exclusive,committed=function()return true end,
        floor=floor.floor,advanceFloor=floor.advanceFloor,
        readState=function()return clone(d.s)end,
        writeState=function(s)d.s=clone(s);d.writes=d.writes+1;return true end,
        hash=function(k)return d.files[k]end,
        copy=function(a,b)d.files[b]=d.files[a];d.writes=d.writes+1;return true end,
        verify=function(c)return c end
    }
    return d,store,floor,io
end
local req={sequence=13,payload=C,base=A}
local encoded=floorMod.encode(12)
for _,n in ipairs({3,12,999999999}) do assert(floorMod.decode(floorMod.encode(n))==n) end
for _,raw in ipairs({"","KSD-LOCAL-FLOOR-V1\nhighest=012\n","KSD-LOCAL-FLOOR-V1\nhighest=2\n",
    "KSD-LOCAL-FLOOR-V1\nhighest=1000000000\n",encoded.."x",encoded:gsub("\n","\r\n"),
    "KSD-LOCAL-FLOOR-V1\nhighest=12.0\n","KSD-LOCAL-FLOOR-V1\nhighest=-12\n"}) do
    local d,store,floor,io=make(raw)
    assert(floor.floor()==nil)
    reject(function()floor.advanceFloor(13)end)
    reject(function()core.install(io,req)end)
    reject(function()core.recover(io,false)end)
    assert(d.writes==0)
end
local d,store,floor,io=make(nil)
reject(function()floor.advanceFloor(13)end)
assert(d.raw==nil and d.writes==0)
d,store,floor,io=make(encoded)
assert(floor.advanceFloor(12) and d.writes==0)
reject(function()floor.advanceFloor(11)end)
assert(floor.advanceFloor(13) and floor.floor()==13 and d.writes==1)
reject(function()core.install(io,req)end)
reject(function()core.recover(io,false)end)
assert(d.writes==1 and d.files.target==A)
-- No network or external service required for ordinary local transactions.
d,store,floor,io=make(encoded)
assert(core.install(io,req) and d.s.highest==13 and floor.floor()==13)
assert(core.recover(io,false) and d.s.highest==13 and d.files.target==A)
reject(function()core.install(io,req)end)
-- Interruption before the floor write leaves the target untouched.
d,store,floor,io=make(encoded)
local put=store.put;store.put=function()return false end
reject(function()core.install(io,req)end)
assert(d.s.highest==13 and d.s.pending==C and d.files.target==A and floor.floor()==12)
store.put=put
assert(core.recover(io,false) and floor.floor()==13 and d.s.pending==nil)
-- If write committed but response failed, recovery can read the new value.
d,store,floor,io=make(encoded)
put=store.put;store.put=function(raw)put(raw);return false end
reject(function()core.install(io,req)end)
assert(d.files.target==A and floor.floor()==13)
store.put=put
assert(core.recover(io,false) and d.s.highest==13 and d.s.pending==nil)
-- Ready-looking state ahead of the floor cannot silently anchor itself.
d,store,floor,io=make(floorMod.encode(11))
reject(function()core.recover(io,false)end)
assert(d.writes==0)
-- Document the limitation: restoring BOTH local records is undetectable.
d,store,floor,io=make(encoded)
assert(core.install(io,req))
d,store,floor,io=make(encoded)
assert(core.install(io,req)) -- intentionally demonstrates residual risk
print("OK offline floor: strict format; missing/corrupt/old record rejection; offline install/recovery; interrupted write; full rollback limitation")

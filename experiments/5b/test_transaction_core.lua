local core=dofile("experiments/5b/transaction_core.lua")
local A,B,C=string.rep("a",64),string.rep("b",64),string.rep("c",64)
local BASE="ec054a70f26dac9fb1e6ef7e86607c5de4f612f85dc69cd0ebf6701f80cb5287"
local function clone(x)
    if type(x)~="table" then return x end
    local t={};for k,v in pairs(x) do t[k]=clone(v) end;return t
end
local function initial()
    return {s={highest=12,active=A,slot=0,backup=B},floor=12,exclusive=true,committed=true,
        files={target=A,slotA=B,base=BASE,candidate=C}}
end
local function adapter(d,cut)
    local writes=0
    local function checkpoint()
        writes=writes+1
        if writes==cut then error("simulated power loss") end
        return true
    end
    return {
        exclusive=function()return d.exclusive end,
        committed=function()return d.committed end,
        readState=function()return clone(d.s) end,
        hash=function(k)return d.files[k] end,
        floor=function()return d.floor end,
        advanceFloor=function(n)assert(n>=d.floor);d.floor=n;return checkpoint() end,
        writeState=function(s)d.s=clone(s);return checkpoint() end,
        copy=function(src,dst)d.files[dst]=d.files[src];return checkpoint() end,
        verify=function(c)if c.authenticated then return clone(c) end end
    }
end
local function request()
    return {sequence=13,payload=C,base=A,authenticated=true}
end
local function consistent(d)
    return d.s.pending==nil and d.s.active==d.files.target
        and d.s.backup==d.files[d.s.slot==0 and "slotA" or "slotB"]
        and d.s.highest==d.floor
end
local function crash(fn)
    local ok,err=pcall(fn)
    assert(not ok and tostring(err):find("simulated power loss",1,true),tostring(err))
end
local function reject(fn) assert(not pcall(fn),"unexpected acceptance") end
local stages={initial()}
for cut=1,5 do
    local d=initial()
    crash(function()core.install(adapter(d,cut),request())end)
    assert(d.s.highest>=12 and d.floor>=12 and d.floor<=d.s.highest)
    assert(d.files[d.s.slot==0 and "slotA" or "slotB"]==d.s.backup)
    if cut==1 then assert(d.files.slotA==B and d.files.target==A) end
    stages[#stages+1]=d
end
local done=initial();assert(core.install(adapter(done),request()))
assert(consistent(done) and done.s.highest==13 and done.files.target==C)
local count=0
for _,stage in ipairs(stages) do
    for _,base in ipairs({false,true}) do
        local expected=base and BASE or stage.s.backup
        -- Recovery writes state, optional floor advance, target, final state.
        local total=stage.floor<stage.s.highest and 4 or 3
        for cut=1,total do
            local d=clone(stage)
            crash(function()core.recover(adapter(d,cut),base)end)
            assert(core.recover(adapter(d),base))
            assert(consistent(d) and d.s.highest==stage.s.highest and d.files.target==expected)
            count=count+1
        end
    end
end
for cut=1,4 do
    local d=initial();d.files.slotA=C
    reject(function()core.recover(adapter(d),false)end)
    crash(function()core.recover(adapter(d,cut),true)end)
    assert(core.recover(adapter(d),true))
    assert(consistent(d) and d.files.target==BASE and d.s.highest==12)
end
local restored=clone(done);assert(core.recover(adapter(restored),false))
reject(function()core.install(adapter(restored),request())end)
local invalid={
    function(d,c)d.exclusive=false end,
    function(d,c)d.committed=false end,
    function(d,c)d.floor=13 end,
    function(d,c)d.s.highest=12.5 end,
    function(d,c)d.s.slot=2 end,
    function(d,c)d.s.backup="bad" end,
    function(d,c)d.files.target=B end,
    function(d,c)d.files.candidate=B end,
    function(d,c)c.authenticated=false end,
    function(d,c)c.base=B end,
    function(d,c)c.sequence=12 end,
    function(d,c)c.payload=A end
}
for _,mutate in ipairs(invalid) do
    local d,c=initial(),request();mutate(d,c)
    reject(function()core.install(adapter(d),c)end)
    assert(d.files.slotB==nil,"unexpected backup write")
end
local d=initial();d.files.base=C
reject(function()core.recover(adapter(d),true)end)
-- Adapter failure before target change must fail closed.
d=initial();local io=adapter(d);io.advanceFloor=function()return false end
reject(function()core.install(io,request())end)
assert(d.files.target==A and d.s.highest==13 and d.s.pending==C and d.floor==12)
assert(core.recover(adapter(d),false) and consistent(d) and d.s.highest==13)
print("OK Lua: 5 installation cuts; "..count.." recovery cuts; 4 damaged-backup cuts; 12 rejected candidates; base/floor failures")

-- Same-payload renewal is publication-only. Even a valid renewal must not
-- reserve a device sequence or alter the active file, backups or floor.
local function baseline()
    return {sequence=12,payload=A,base=B,version="1.3.0",size=123566,
        authenticated=true,expired=true}
end
local function renewed()
    local c=baseline();c.sequence=13;c.expired=false;return c
end
local function renewal_adapter(d)
    local io=adapter(d)
    io.verify=function(c)
        if c.authenticated==true and c.expired==false then return clone(c) end
    end
    io.verifyBaseline=function(b)
        if b.authenticated==true then return clone(b) end
    end
    io.writeState=function()error("renewal must not write state")end
    io.copy=function()error("renewal must not copy files")end
    io.advanceFloor=function()error("renewal must not advance floor")end
    return io
end
d=initial();d.files.candidate=A
assert(core.inspectRenewal(renewal_adapter(d),renewed(),baseline())=="already_installed")
assert(consistent(d) and d.s.highest==12 and d.files.slotA==B and d.files.slotB==nil)
reject(function()core.install(renewal_adapter(d),renewed())end)
local invalid_renewals={
    function(c,b,d)c.authenticated=false end,
    function(c,b,d)b.authenticated=false end,
    function(c,b,d)c.expired=true end,
    function(c,b,d)c.sequence=12 end,
    function(c,b,d)b.sequence=13 end,
    function(c,b,d)c.version="1.3.1" end,
    function(c,b,d)c.base=C end,
    function(c,b,d)c.size=123567 end,
    function(c,b,d)c.payload=C end,
    function(c,b,d)b.payload=C end,
    function(c,b,d)d.files.candidate=C end,
    function(c,b,d)d.s.pending=C end,
    function(c,b,d)d.floor=11 end,
    function(c,b,d)d.exclusive=false end,
    function(c,b,d)c.size=1048577 end,
    function(c,b,d)c.version="1.3" end
}
for _,mutate in ipairs(invalid_renewals) do
    local c,b,d=renewed(),baseline(),initial();d.files.candidate=A
    mutate(c,b,d)
    reject(function()core.inspectRenewal(renewal_adapter(d),c,b)end)
    assert(d.s.highest==12 and d.files.target==A and d.files.slotA==B and d.files.slotB==nil)
end
-- A genuine later installation remains possible; the renewal is not consumed.
d=initial();d.files.candidate=A
assert(core.inspectRenewal(renewal_adapter(d),renewed(),baseline())=="already_installed")
d.files.candidate=C
local c=request();c.sequence=14
assert(core.install(adapter(d),c) and consistent(d) and d.s.highest==14)
print("OK renewal: expired authenticated baseline; read-only classification; 16 rejected cases; later install")

-- A ready-looking local state ahead of the independent floor cannot install.
d=initial();d.floor=11
reject(function()core.install(adapter(d),request())end)
assert(d.files.slotB==nil and d.s.highest==12 and d.floor==11)
print("OK install refuses unanchored ready state")

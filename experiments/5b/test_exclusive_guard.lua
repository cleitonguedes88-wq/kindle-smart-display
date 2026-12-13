local guard=dofile("experiments/5b/exclusive_guard.lua")
local lockmod=dofile("experiments/5b/host_lock.lua")
local mode,path=arg[1],arg[2]
local lock=lockmod.new(path)
if mode=="hold" then
    local h=assert(lock.acquire())
    io.write("held\n");io.flush()
    io.read("*l")
    assert(lock.release(h))
    return
elseif mode=="try" then
    local h=lock.acquire()
    if not h then os.exit(2) end
    assert(lock.release(h));return
end
assert(mode=="guard")
local function reject(fn)assert(not pcall(fn),"unexpected acceptance")end
local core=dofile("experiments/5b/transaction_core.lua")
local A,B,C=string.rep("a",64),string.rep("b",64),string.rep("c",64)
local d={state={highest=12,active=A,slot=0,backup=B},floor=12,
    files={target=A,slotA=B,candidate=C},writes=0,legacy=true}
local function clone(s)local t={};for k,v in pairs(s)do t[k]=v end;return t end
local adapter={
    committed=function()return true end,
    readState=function()return clone(d.state)end,
    floor=function()return d.floor end,
    hash=function(k)return d.files[k]end,
    verify=function(c)return c end,
    writeState=function(s)d.writes=d.writes+1;d.state=clone(s);return true end,
    copy=function(a,b)d.writes=d.writes+1;d.files[b]=d.files[a];return true end,
    advanceFloor=function(n)d.writes=d.writes+1;d.floor=n;return true end
}
local function stopped()return d.legacy end
local candidate={sequence=13,payload=C,base=A}
local function install(io)return core.install(io,candidate)end
-- Busy lock rejects even a valid candidate; no writes.
local h=assert(lock.acquire())
reject(function()guard.run(lock,stopped,adapter,install)end)
assert(d.writes==0 and lock.release(h))
for _,v in ipairs({false,"unknown"})do
    d.legacy=v
    reject(function()guard.run(lock,stopped,adapter,install)end)
    assert(d.writes==0)
end
d.legacy=true
-- Exceptions release the descriptor; escaped guard cannot write afterward.
local escaped
reject(function()guard.run(lock,stopped,adapter,function(io)
    escaped=io;error("injected failure")
end)end)
reject(function()escaped.copy("target","slotB")end)
assert(d.writes==0)
-- Losing legacy-stop proof after reservation prevents floor/target writes.
local original=adapter.writeState
adapter.writeState=function(s)local ok=original(s);d.legacy=false;return ok end
reject(function()guard.run(lock,stopped,adapter,install)end)
assert(d.writes==2 and d.state.highest==13 and d.floor==12 and d.files.target==A)
adapter.writeState=original;d.legacy=true
assert(guard.run(lock,stopped,adapter,function(io)return core.recover(io,false)end))
assert(d.floor==13 and d.state.highest==13 and d.state.pending==nil and d.files.target==A)
-- Once recovered, a later candidate can install while lock is held.
candidate.sequence=14
assert(guard.run(lock,stopped,adapter,install))
assert(d.floor==14 and d.files.target==C)
print("OK exclusive guard: busy, legacy unknown, exception, escaped adapter, lost proof, recovery and install")

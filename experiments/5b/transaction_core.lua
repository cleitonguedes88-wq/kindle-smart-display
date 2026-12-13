-- Experimental transaction core. NOT an installable KOReader plugin.
-- Adapter operations below are trusted, exclusive and independently verified.
-- No network, FFI, filesystem, activation, migration or manifest parser here.
local M={}
local BASE="ec054a70f26dac9fb1e6ef7e86607c5de4f612f85dc69cd0ebf6701f80cb5287"
local function seq(n)
    return type(n)=="number" and n>=3 and n<=999999999 and n==math.floor(n)
end
local function hash(h)
    return type(h)=="string" and #h==64 and h:match("^[0-9a-f]+$")~=nil
end
local function clone(s)
    return {highest=s.highest,active=s.active,slot=s.slot,backup=s.backup,pending=s.pending}
end
local function same(a,b)
    return type(a)=="table" and a.highest==b.highest and a.active==b.active
        and a.slot==b.slot and a.backup==b.backup and a.pending==b.pending
end
local function state(io)
    assert(io.exclusive()==true and io.committed()==true,"no exclusive V2")
    local s=io.readState()
    local floor=io.floor()
    assert(type(s)=="table" and seq(s.highest) and seq(floor) and s.highest>=floor
        and (s.slot==0 or s.slot==1) and hash(s.active) and hash(s.backup)
        and (s.pending==nil or hash(s.pending)),"invalid or stale state")
    return clone(s)
end
local function slot(n) return n==0 and "slotA" or "slotB" end
local function backup(io,s) return io.hash(slot(s.slot))==s.backup end
local function ready(io,s)
    return s.pending==nil and backup(io,s) and io.hash("target")==s.active
end
local function save(io,s)
    assert(io.exclusive()==true,"lost exclusive control")
    assert(io.writeState(clone(s))==true and same(io.readState(),s),"state write failed")
end
local function copy(io,source,dest,expected)
    assert(io.exclusive()==true and io.hash(source)==expected,"source mismatch")
    assert(io.copy(source,dest)==true and io.hash(dest)==expected,"copy failed")
end
local function anchor(io,n)
    -- Advance independent monotonic floor before changing target.
    -- If reservation succeeded but advance was interrupted, recovery retries.
    assert(io.exclusive()==true and io.committed()==true,"lost exclusive control")
    local old=io.floor()
    assert(seq(old) and old<=n,"invalid floor")
    if old<n then assert(io.advanceFloor(n)==true,"floor advance failed") end
    assert(io.floor()==n,"floor not confirmed")
end
function M.install(io,candidate)
    local s=state(io)
    assert(ready(io,s) and io.floor()==s.highest,"not ready")
    -- verify() is a trusted adapter, not a cryptographic implementation.
    -- It must bind the entire manifest and payload, validate expiry and base.
    local c=io.verify(candidate)
    assert(type(c)=="table" and seq(c.sequence) and c.sequence>s.highest
        and hash(c.payload) and c.base==s.active and c.payload~=s.active
        and io.hash("candidate")==c.payload,"candidate rejected")
    local free=1-s.slot
    copy(io,"target",slot(free),s.active)
    s={highest=c.sequence,active=s.active,slot=free,backup=s.active,pending=c.payload}
    save(io,s)
    anchor(io,s.highest)
    copy(io,"candidate","target",c.payload)
    s.active=c.payload;s.pending=nil
    save(io,s)
    return true
end
function M.recover(io,use_base)
    local s=state(io)
    assert(s.pending~=nil or io.floor()==s.highest,"unanchored ready state")
    local source,selected=slot(s.slot),s.backup
    if use_base==true then
        source,selected="base",BASE
        assert(io.hash(source)==selected,"base mismatch")
        if not backup(io,s) then
            local free=1-s.slot
            copy(io,source,slot(free),selected)
            s.slot=free;s.backup=selected
        end
    else
        assert(use_base==false and backup(io,s),"backup mismatch")
    end
    s.pending=selected
    save(io,s)
    anchor(io,s.highest)
    copy(io,source,"target",selected)
    s.active=selected;s.pending=nil
    save(io,s)
    return true
end

-- Publication-only renewal: do not install an already active payload.
-- verifyBaseline must authenticate the reference even if it has expired;
-- verify must authenticate the new manifest, expiry and actual payload.
-- Neither adapter may mutate the transaction state.
local function release(c)
    return type(c)=="table" and seq(c.sequence)
        and hash(c.payload) and hash(c.base)
        and type(c.version)=="string" and #c.version<=24
        and c.version:match("^%d+%.%d+%.%d+$")~=nil
        and type(c.size)=="number" and c.size>=1 and c.size<=1048576
        and c.size==math.floor(c.size)
end
function M.inspectRenewal(io,candidate,baseline)
    local s=state(io)
    assert(ready(io,s) and io.floor()==s.highest,"not ready")
    local c,b=io.verify(candidate),io.verifyBaseline(baseline)
    assert(release(c) and release(b),"invalid release metadata")
    assert(b.payload==s.active and c.payload==s.active
        and c.sequence>b.sequence and c.sequence>s.highest
        and c.base==b.base and c.version==b.version and c.size==b.size
        and io.hash("candidate")==s.active,"not a compatible renewal")
    -- No local sequence reservation, floor advance or state/backup change.
    -- This is informational, not authorization to install.
    return "already_installed"
end

return M

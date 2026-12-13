-- Offline monotonic reference, experimental. NOT rollback-proof.
-- All records can be restored together by a local writer. The reference is
-- redundant metadata for accidental failures, not an independent authority.
-- Adapter: read() returns exact bytes; put(bytes) atomically/durably replaces
-- an existing record. Caller must hold exclusive control throughout.
-- Missing/corrupt record never initializes automatically.
local M={}
local function valid(n)
    return type(n)=="number" and n>=3 and n<=999999999 and n==math.floor(n)
end
local function encode(n)
    assert(valid(n),"invalid sequence")
    return "KSD-LOCAL-FLOOR-V1\nhighest="..string.format("%d",n).."\n"
end
local function decode(raw)
    if type(raw)~="string" or #raw>40 then return nil end
    local digits=raw:match("^KSD%-LOCAL%-FLOOR%-V1\nhighest=([1-9][0-9]*)\n$")
    if not digits or #digits>9 then return nil end
    local n=tonumber(digits)
    if valid(n) and raw==encode(n) then return n end
end
M.encode=encode
M.decode=decode
function M.new(store)
    local function floor()
        assert(store.exclusive()==true,"no exclusive access")
        return decode(store.read())
    end
    local function advance(n)
        local old=floor()
        assert(valid(old) and valid(n) and n>=old,"invalid or decreasing floor")
        if n==old then return true end
        assert(store.exclusive()==true,"exclusive access lost")
        assert(store.put(encode(n))==true,"floor write failed")
        assert(floor()==n,"floor readback failed")
        return true
    end
    return {floor=floor,advanceFloor=advance}
end
return M

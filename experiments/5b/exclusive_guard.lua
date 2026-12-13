-- Experimental guard, not a KOReader plugin.
-- legacyStopped is an independently established precondition; the old
-- updater ignores this lock. A mere marker/file existence is not sufficient.
local M={}
function M.run(lock,legacyStopped,io,operation)
    local handle=lock.acquire()
    assert(handle~=nil,"updater busy or lock unavailable")
    local live=true
    local function exclusive()
        return live and lock.held(handle)==true and legacyStopped()==true
    end
    local ok,result=pcall(function()
        assert(exclusive(),"legacy updater not proven stopped")
        local guarded=setmetatable({exclusive=exclusive},{__index=io})
        -- Check the guard again at each mutation boundary.
        for _,name in ipairs({"writeState","copy","advanceFloor"}) do
            guarded[name]=function(...)
                assert(exclusive(),"exclusive control lost")
                return io[name](...)
            end
        end
        return operation(guarded)
    end)
    live=false
    local released,success=pcall(lock.release,handle)
    assert(released and success==true,"lock release failed; stop")
    if not ok then error(result,0) end
    return result
end
return M

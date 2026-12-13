-- Experimental orchestrator; no device I/O. Old service's verification
-- returns nil on success and throws on rejection. Adapter must use the pinned
-- original implementation, not an arbitrary verifier or a boolean stub.
local M={}
local gate=dofile("experiments/141/boot_gate.lua")
local BASE="6f95bb47ba2873f3b3d2cda3e0027b3933c1c5de991c2669aa8dfe98d5d6c625"
local OLD="4eab746cf8040714864674cca6f6fd0748340e77d3a6c3971c83e8628132a993"
local NEW="46bc0257c1ad160b9659d85a9d9e8fc1721a074ac7915639612b2e2678ad3507"
M.BASE,M.OLD,M.NEW=BASE,OLD,NEW
local function digest(s)
    return type(s)=="string" and #s==64 and not s:find("[^0-9a-f]")
end
local function snapshot(p,bytes,historical)
    assert(type(bytes)=="string" and #bytes>0 and #bytes<=1048576 and bytes:byte(1)~=27 and p.hash(bytes)==NEW,"candidate mismatch")
    assert(p.checkSyntax(bytes)==true,"service syntax invalid")
    local st=p.readState()
    assert(st.highest==14 and st.pending=="-" and st.backup==BASE and digest(st.active),"state incompatible")
    local display,manifest,sig=p.read("display"),p.read("manifest"),p.read("signature")
    assert(type(display)=="string" and #display>0 and #display<=1048576 and type(manifest)=="string" and #manifest>0 and #manifest<=2048 and type(sig)=="string" and #sig==384,"invalid input length")
    local m
    if historical then
        -- This adapter verifies exactly the same signed schema, key, project,
        -- channel, sequence, base, size and digest, but classifies expiration.
        -- Never invoke it on a write path.
        m=p.authenticateHistorical(manifest,sig,{highest=13,active=BASE})
        assert(m.timeStatus=="valid" or m.timeStatus=="expired","manifest time unproven")
    else
        m=p.authenticate(manifest,sig,{highest=13,active=BASE})
    end
    assert(m.seq==14 and m.version=="1.4.1" and m.base==BASE and m.sha==st.active and m.size==#display,"manifest mismatch")
    -- Real OTA 5 verifyPayload throws on error and returns nil on success.
    -- Reject explicit false as well; independently check length and digest.
    local result=p.verifyPayload(display,m)
    assert(result==nil or result==true,"payload rejected")
    assert(p.hash(display)==st.active and display:find(bytes,1,true),"display mismatch")
    assert(p.baselineOK()==true and p.hash(p.read("backup"))==BASE,"backup invalid")
    local current=p.read("service")
    assert(p.hash(current)==OLD or p.hash(current)==NEW,"unknown service")
    assert(not p.exists("alternate"),"unexpected alternate slot")
    if p.exists("previous") then assert(p.hash(p.read("previous"))==OLD,"previous service invalid")
    else assert(p.hash(current)==OLD,"previous service missing") end
    return {highest=14,pending="-",active=st.active,manifest=p.hash(manifest),signature=p.hash(sig),service=NEW},current,m.timeStatus
end
local function same(a,b)
    for _,k in ipairs({"highest","pending","active","manifest","signature","service"}) do assert(a[k]==b[k],"binding changed") end
end
local function locked(p,callback)
    return p.withLock(function()
        assert(p.lockHeld()==true,"exclusive lock not held")
        return callback()
    end)
end
local function gatePort(p,bytes,historical)
    local q=setmetatable({}, {__index=p})
    q.authenticatedBinding=function()
        assert(p.lockHeld()==true,"exclusive lock lost")
        return snapshot(p,bytes,historical)
    end
    q.withGateLock=function(f)
        assert(p.lockHeld()==true,"exclusive lock lost")
        return f() -- outer lock already held
    end
    q.writeIntent=function(raw)
        assert(p.lockHeld()==true,"exclusive lock lost")
        assert(not p.intentExists(),"intent already exists")
        p.writeIntent(raw)
    end
    return q
end
function M.prepare(p,bytes,confirmed)
    assert(confirmed==true,"confirmation required")
    return locked(p,function()
        local q=gatePort(p,bytes)
        local _,current=snapshot(p,bytes)
        assert(p.hash(current)==OLD,"already replaced; do not prepare again")
        return gate.prepare(q,true)
    end)
end
function M.commit(p,bytes,confirmed)
    assert(confirmed==true,"confirmation required")
    return locked(p,function()
        local q=gatePort(p,bytes)
        local function guard()
            assert(p.lockHeld()==true,"exclusive lock lost")
            assert(gate.assertReady(q)==true,"reboot gate rejected")
        end
        guard()
        local original,current=snapshot(p,bytes)
        if p.hash(current)==NEW then
            guard()
            return "already_restart_required"
        end
        if not p.exists("previous") then
            guard()
            p.put("previous",current)
        end
        assert(p.hash(p.read("previous"))==OLD,"previous backup not verified")
        guard()
        local again,service=snapshot(p,bytes);same(original,again)
        assert(service==current,"service changed")
        guard()
        p.put("service",bytes)
        assert(p.hash(p.read("service"))==NEW,"replacement failed verification")
        -- Keep legacy disabled and intent intact. Re-enable/restart is a separate
        -- future stage; never execute the service or update state in this session.
        return "restart_required"
    end)
end
-- Advisory, read-only completion. Never writes settings, loads the service,
-- resets the sequence, or authorizes a new service replacement.
function M.reviewCompletion(p,bytes)
    return locked(p,function()
        assert(p.hash(p.read("service"))==NEW,"replacement not completed")
        assert(p.exists("previous") and p.hash(p.read("previous"))==OLD,"previous service invalid")
        local q=gatePort(p,bytes,true)
        assert(gate.assertReady(q)==true,"completion gate rejected")
        local first,current,status=snapshot(p,bytes,true)
        assert(p.hash(current)==NEW,"service changed")
        assert(gate.assertReady(q)==true,"completion gate changed")
        local again,after,lastStatus=snapshot(p,bytes,true)
        same(first,again)
        assert(after==current and status==lastStatus and p.lockHeld()==true,"completion changed")
        return {status="manual_reenable_review",manifestTime=status,writeAuthorized=false}
    end)
end
return M

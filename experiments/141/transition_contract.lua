-- Experimental transition contract. No filesystem or network adapters.
-- Must not be loaded by the deployed plugin.
local M={}
M.BASE="6f95bb47ba2873f3b3d2cda3e0027b3933c1c5de991c2669aa8dfe98d5d6c625"
M.OLD="4eab746cf8040714864674cca6f6fd0748340e77d3a6c3971c83e8628132a993"
M.NEW="5cd922040321a3b99b920b32dd6db3ea00f72127f3cb54f8fda643f5d9414fea"
M.SEQ=14
M.VERSION="1.4.1"
-- Ports: withExclusive(callback), assertExclusive(), read(name), hash(bytes),
-- authenticate(manifest,sig,baseState), verifyPayload(bytes,m), checkSyntax(bytes),
-- baselineOK(), readState(), exists(name), put(name,bytes).
-- Production adapter must prove no legacy operation running, including deferred
-- callbacks. A cooperative lock alone is not proof. put must be durable.
function M.transition(p,bytes,confirmed)
    assert(confirmed==true,"confirmation required")
    return p.withExclusive(function()
        local function guard() assert(p.assertExclusive()==true,"exclusive control required") end
        guard()
        assert(type(bytes)=="string" and #bytes>0 and #bytes<=1048576 and bytes:byte(1)~=27 and p.hash(bytes)==M.NEW,"invalid service")
        assert(p.checkSyntax(bytes)==true,"invalid syntax")
        local function snapshot()
            guard()
            local st=p.readState()
            assert(st.highest==M.SEQ and st.pending=="-" and st.backup==M.BASE,"unexpected state")
            local payload=p.read("display")
            local manifest=p.read("manifest")
            local signature=p.read("signature")
            assert(#signature==384,"signature size")
            local m=p.authenticate(manifest,signature,{highest=M.SEQ-1,active=M.BASE})
            assert(m.seq==M.SEQ and m.version==M.VERSION and m.base==M.BASE and m.sha==st.active,"unexpected manifest")
            assert(p.verifyPayload(payload,m)==true and p.hash(payload)==st.active and payload:find(bytes,1,true),"display mismatch")
            assert(p.baselineOK()==true,"recovery base invalid")
            return {active=st.active,manifest=manifest,signature=signature,payload=payload}
        end
        local first=snapshot()
        local current=p.read("service")
        if p.hash(current)==M.NEW then
            assert(p.exists("previous") and p.hash(p.read("previous"))==M.OLD,"previous service invalid")
            return "already"
        end
        assert(p.hash(current)==M.OLD,"unknown service")
        assert(not p.exists("alternate"),"alternate slot present")
        assert(p.hash(p.read("backup"))==M.BASE,"backup invalid")
        if not p.exists("previous") then guard(); p.put("previous",current) end
        assert(p.hash(p.read("previous"))==M.OLD,"previous service invalid")
        local after=snapshot()
        for k,v in pairs(first) do assert(after[k]==v,"snapshot changed") end
        assert(p.read("service")==current and not p.exists("alternate") and p.hash(p.read("backup"))==M.BASE,"files changed")
        guard(); p.put("service",bytes)
        assert(p.hash(p.read("service"))==M.NEW,"service write invalid")
        -- Never reload or restore the old service in this session.
        return "restart_required"
    end)
end
return M

-- Integrated experimental migration adapter, not a plugin or device entry point.
-- Only the orchestration methods are exposed; no raw write port escapes.
-- crypto must be the pinned OTA 5 primitive; the host test uses a fixture.
-- singleInstance is independently established by the caller, never inferred
-- from a clear process census. Absence/uncertainty fails closed.
local Lock=dofile("experiments/141/native_lock.lua")
local Provision=dofile("experiments/141/provision_lock.lua")
local Put=dofile("experiments/141/durable_put.lua")
local Files=dofile("experiments/141/file_ports.lua")
local Paths=dofile("experiments/141/runtime_paths.lua")
local Auth=dofile("experiments/141/historical_lua.lua")
local Gate=dofile("experiments/141/boot_gate.lua")
local Orchestrator=dofile("experiments/141/transition_orchestrator.lua")
local M={}
local function digest(s)
    return type(s)=="string" and #s==64 and not s:find("[^0-9a-f]")
end
local function decodeState(raw)
    local seq,active,backup,pending=raw:match("^KSD%-STATE%-V1\nhighest=(%d+)\nactive=([0-9a-f]+)\nbackup=([0-9a-f%-]+)\npending=([0-9a-f%-]+)\n$")
    assert(seq and #seq<=9 and seq:match("^[1-9]%d*$") and digest(active) and (backup=="-" or digest(backup)) and (pending=="-" or digest(pending)),"invalid state")
    local n=tonumber(seq);assert(n>=3 and n<=999999999,"invalid sequence")
    return {highest=n,active=active,backup=backup,pending=pending}
end
local function build(root,state,lfs,crypto,context)
    assert(type(crypto)=="function" and type(context)=="table","trusted runtime required")
    local lock
    local function held()return lock~=nil and lock.held() end
    local function ensureLock()if not lock then lock=Lock.new(state.."/transition-141.lock",lfs) end end
    local function hash(bytes)
        local h=crypto(nil,nil,bytes);assert(digest(h),"invalid SHA256");return h
    end
    assert(hash("abc")=="ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad","crypto self-test failed")
    local function read(path,n)
        local f=assert(io.open(path,"rb"));local s=f:read(n+1);assert(f:close());assert(type(s)=="string" and #s<=n,"bounded read failed");return s
    end
    local function checkSyntax(bytes)
        if type(bytes)~="string" or #bytes==0 or #bytes>1048576 or bytes:byte(1)==27 then return false end
        return (loadstring(bytes,"@KSD-141-experimental"))~=nil -- compile, never execute
    end
    local p=Files.new(root,state,{
        mode=function(path)return lfs.symlinkattributes(path,"mode")end,
        read=read,hash=hash,decodeState=decodeState,
        put=function(path,bytes)
            assert(held(),"lock not held")
            return Put.put(path,bytes,lfs,held)
        end,
    },held)
    p.withLock=function(fn)ensureLock();return lock.withLock(fn)end
    p.lockHeld=held
    p.hash=hash
    p.checkSyntax=checkSyntax
    local function now()
        local n=context.clock();assert(type(n)=="number","clock unavailable");return n
    end
    p.authenticateHistorical=function(raw,sig,st)
        return Auth.review(raw,sig,st,now(),crypto)
    end
    p.authenticate=function(raw,sig,st)
        local m=Auth.review(raw,sig,st,now(),crypto)
        assert(m.timeStatus=="valid","manifest expired")
        return m
    end
    p.verifyPayload=function(bytes,m)
        assert(#bytes==m.size and hash(bytes)==m.sha and checkSyntax(bytes),"payload invalid")
    end
    p.readBootId=context.readBootId or Gate.readLinuxBootId
    p.disabledSettings=function()return context.disabledSettings()end
    p.loaderState=function()return context.loaderState()end
    p.cachedService=function()return context.cachedService()end
    p.singleInstance=function()
        return type(context.singleInstance)=="function" and context.singleInstance()==true
    end
    -- Only orchestration entry points, no caller access to p.put/writeIntent.
    return {
        progress=function(bytes)return Orchestrator.progress(p,bytes)end,
        prepare=function(bytes,confirmed)
            assert(confirmed==true,"confirmation required")
            -- Preflight before any write; exclusive create only, then recheck
            -- the authenticated snapshot under the persistent lock.
            Provision.provision(state,lfs,function()return Orchestrator.preflight(p,bytes)end)
            ensureLock()
            return Orchestrator.prepare(p,bytes,confirmed)
        end,
        commit=function(bytes,confirmed)return Orchestrator.commit(p,bytes,confirmed)end,
        reviewCompletion=function(bytes)return Orchestrator.reviewCompletion(p,bytes)end,
        reviewLoaded=function(bytes)return Orchestrator.reviewLoaded(p,bytes)end,
    }
end
-- Future Kindle adapter must supply audited context and pinned primitive,
-- and provision the persistent lock separately. No automatic entry point.
function M.kindle(storage,lfs,crypto,context)
    local root,state=Paths.kindle(storage,lfs)
    assert(type(context)=="table" and context.readBootId==nil,"device boot source cannot be replaced")
    return build(root,state,lfs,crypto,context)
end
-- Host test constructor intentionally refuses any device path.
function M.hostTest(root,storage,lfs,crypto,context)
    assert(root:match("^/tmp/ksd%-integrated%.[A-Za-z0-9_]+$"),"host scratch required")
    local resolved,state=Paths.resolve(storage,lfs,root)
    return build(resolved,state,lfs,crypto,context)
end
return M

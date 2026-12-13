-- Experimental bounded filesystem port. Not a device adapter or plugin.
-- ioOps must be supplied by an audited caller: mode (lstat), bounded read,
-- verified put, hash, decodeState. Paths come from trusted runtime, never UI.
-- Caller must hold independent process exclusion: checks alone cannot prevent
-- non-cooperative writers or a symlink/rename race.
local M={}
local BASE="ec054a70f26dac9fb1e6ef7e86607c5de4f612f85dc69cd0ebf6701f80cb5287"
local OLD="4eab746cf8040714864674cca6f6fd0748340e77d3a6c3971c83e8628132a993"
local NEW="3d68e7ea58e236abf781b439bedc8d72e67fd280a79aa4f98c4244c03a5846c3"
local MAX=1048576
local function pathOK(p)
    if type(p)~="string" or p:sub(1,1)~="/" or #p<2 or p:sub(-1)=="/" or p:find("//",1,true) or p:find("%c") then return false end
    for s in p:gmatch("[^/]+") do
        if s=="." or s==".." then return false end
    end
    return true
end
function M.new(root,stateDir,ioOps,held)
    assert(pathOK(root) and pathOK(stateDir),"noncanonical root")
    assert(type(held)=="function","lock required")
    local displayDir=root.."/plugins/digitalclock.koplugin"
    local serviceDir=root.."/plugins/ksd_ota_validacao.koplugin"
    assert(stateDir~=displayDir and stateDir~=serviceDir,"state path aliases plugin")
    local paths={
        display={displayDir.."/main.lua",MAX},
        service={serviceDir.."/service.lua",MAX},
        baseline={serviceDir.."/baseline.txt",MAX},
        marker={stateDir.."/activated.txt",64},
        state={stateDir.."/state.txt",512},
        manifest={stateDir.."/manifest.txt",2048},
        signature={stateDir.."/manifest.sig",384},
        backup={stateDir.."/backup-main.txt",MAX},
        alternate={stateDir.."/backup-main-alt.txt",MAX},
        previous={stateDir.."/service-before-141.lua",MAX},
        intent={stateDir.."/transition-141.intent",512},
    }
    local function stat(p)
        local m,err,errno=ioOps.mode(p)
        if m==nil then assert(errno==2,"path status unavailable: "..tostring(err));return nil end
        return m
    end
    local function safe(path)
        assert(pathOK(path),"invalid path")
        local current=""
        local parent=assert(path:match("^(.*)/[^/]+$"))
        for part in parent:gmatch("[^/]+") do
            current=current.."/"..part
            assert(stat(current)=="directory","unsafe parent")
        end
        local m=stat(path)
        assert(m==nil or m=="file","unsafe leaf")
        return m
    end
    local function entry(name) return assert(paths[name],"unknown file") end
    local p={}
    function p.exists(name)
        return safe(entry(name)[1])=="file"
    end
    function p.read(name)
        local e=entry(name)
        assert(safe(e[1])=="file","missing file")
        local b=ioOps.read(e[1],e[2])
        assert(type(b)=="string" and #b>0 and #b<=e[2],"invalid read")
        return b
    end
    -- Fixed inventory only; do not read or remove temporary bytes.
    function p.temporaryStatus()
        local entries={}
        for _,name in ipairs({"intent","previous","service"}) do
            local path=entry(name)[1]
            for _,suffix in ipairs({".ksd-tmp",".ksd-141-tmp"}) do
                local present=safe(path..suffix)
                if present=="file" then entries[#entries+1]={name=name,suffix=suffix} end
            end
        end
        return entries
    end
    function p.readState()
        assert(p.read("marker")=="KSD-OTA-ACTIVATED-V1\n","invalid activation")
        return ioOps.decodeState(p.read("state"))
    end
    function p.baselineOK()
        return ioOps.hash(p.read("baseline"))==BASE
    end
    local function write(name,b)
        local e=entry(name)
        assert(held()==true,"lock not held")
        assert(type(b)=="string" and #b>0 and #b<=e[2],"write size invalid")
        safe(e[1])
        assert(safe(e[1]..".ksd-tmp")==nil,"legacy temporary exists; stop")
        assert(safe(e[1]..".ksd-141-tmp")==nil,"transition temporary exists; stop")
        if name=="intent" then
            assert(not p.exists("intent"),"intent already exists")
        elseif name=="previous" then
            assert(not p.exists("previous") and ioOps.hash(b)==OLD and b==p.read("service"),"previous service mismatch")
        elseif name=="service" then
            assert(ioOps.hash(p.read("service"))==OLD and ioOps.hash(b)==NEW,"service identity mismatch")
            assert(ioOps.hash(p.read("previous"))==OLD and not p.exists("alternate"),"previous or slot invalid")
        else error("write forbidden",0) end
        assert(held()==true,"lock lost")
        ioOps.put(e[1],b)
        assert(p.read(name)==b,"write readback mismatch")
    end
    function p.writeIntent(b)write("intent",b)end
    function p.readIntent()return p.read("intent")end
    function p.intentExists()return p.exists("intent")end
    function p.put(name,b)
        assert(name=="previous" or name=="service","write forbidden")
        write(name,b)
    end
    return p
end
return M

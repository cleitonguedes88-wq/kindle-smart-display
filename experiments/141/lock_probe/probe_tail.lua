-- Only the dedicated scratch directory is writable. Never load OTA service.
local ffi=require("ffi")
local lfs
if ffi.arch=="arm" then
    require("setupkoenv")
    lfs=require("libs/libkoreader-lfs")
else
    assert(ffi.arch=="x64","unsupported test architecture")
    lfs=require("lfs")
end
local root=lfs.currentdir()
assert((ffi.arch=="arm" and root=="/mnt/us/koreader") or
    (ffi.arch=="x64" and root:match("^/tmp/ksd%-lock%-probe%.[A-Za-z0-9_]+$")),"wrong test directory")
local dir=root.."/ksd-lock-test-only"
local path=dir.."/sentinel.txt"
local marker="KSD-LOCK-PROBE-V1\n"
local function intact()
    assert(lfs.symlinkattributes(dir,"mode")=="directory")
    assert(lfs.symlinkattributes(path,"mode")=="file")
    local f=assert(io.open(path,"rb"));local bytes=f:read(#marker+1);f:close()
    return bytes==marker
end
if arg[1] then
    assert(arg[1]=="blocked" or arg[1]=="available","invalid test mode")
    assert(intact(),"scratch content invalid")
    local lock=Lock.new(path,lfs)
    local acquired,reason=lock.acquire()
    if arg[1]=="blocked" then
        if acquired then lock.release();error("unexpected acquisition") end
        assert(type(reason)=="string" and reason:find("lock unavailable",1,true),reason)
    else
        assert(acquired,reason);assert(lock.held());lock.release()
    end
    return
end
print("KSD - TESTE ISOLADO DE BLOQUEIO")
assert(lfs.mkdir(dir),"pasta de teste ja existe ou nao pode ser criada")
local a,b,created,initial
local passed=0
local function step(name,fn)
    assert(fn()==true,name)
    passed=passed+1;print("OK: "..name)
end
local function child(mode)
    local exe=ffi.arch=="arm" and "./luajit" or "luajit"
    local r,_,code=os.execute(exe.." ksd_teste_bloqueio.lua "..mode)
    return r==0 or (r==true and (code==nil or code==0))
end
local ok,err=pcall(function()
    assert(lfs.symlinkattributes(path)==nil,"scratch already exists")
    local f=assert(io.open(path,"wb"));created=true;assert(f:write(marker));assert(f:close())
    initial=assert(lfs.symlinkattributes(path));assert(intact())
    a,b=Lock.new(path,lfs),Lock.new(path,lfs)
    step("Aquisicao e identidade",function()return a.acquire() and a.held()end)
    step("Segunda abertura bloqueada",function()local got,why=b.acquire();return not got and type(why)=="string" and why:find("lock unavailable",1,true)~=nil end)
    step("Segundo processo bloqueado",function()return child("blocked") and a.held()end)
    a.release()
    step("Liberacao entre processos",function()return child("available")end)
    step("Liberacao apos erro",function()
        local success=pcall(a.withLock,function()error("erro de teste")end)
        if success or not b.acquire() then return false end
        local held=b.held();b.release();return held
    end)
    step("Conteudo preservado",intact)
end)
-- Do not remove anything unless this invocation created the scratch file.
for _,lock in pairs({a=a,b=b}) do pcall(lock.release) end
local cleaned=false
if created and initial then
    local current=lfs.symlinkattributes(path)
    if current and current.mode=="file" and current.dev==initial.dev and current.ino==initial.ino then
        cleaned=os.remove(path)==true and lfs.rmdir(dir)==true
    end
elseif not created then
    cleaned=lfs.rmdir(dir)==true
end
if not ok then print("INCONCLUSIVO: "..tostring(err)) end
print(cleaned and "OK: pasta temporaria removida" or "INCONCLUSIVO: limpeza da pasta temporaria")
print("Resultado: "..passed.."/6. Nao autoriza instalacao.")
if not ok or not cleaned or passed~=6 then os.exit(1) end

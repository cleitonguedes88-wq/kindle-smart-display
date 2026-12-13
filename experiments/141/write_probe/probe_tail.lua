-- Only this newly created scratch directory may be modified.
local ffi=require("ffi")
local lfs
if ffi.arch=="arm" then
    require("setupkoenv")
    lfs=require("libs/libkoreader-lfs")
else
    assert(ffi.arch=="x64","unsupported architecture")
    lfs=require("lfs")
end
local root=lfs.currentdir()
assert((ffi.arch=="arm" and root=="/mnt/us/koreader") or
    (ffi.arch=="x64" and root:match("^/tmp/ksd%-write%-probe%.[A-Za-z0-9_]+$")),"wrong test directory")
assert(not arg[1],"unexpected argument")
local dir=root.."/ksd-write-test-only"
local lockPath=dir.."/lock.txt"
local target=dir.."/sentinel.txt"
local temp=target..".ksd-141-tmp"
local marker="KSD-WRITE-PROBE-V1\n"
local function stat(path)return lfs.symlinkattributes(path)end
local function read(path,n)
    assert(lfs.symlinkattributes(path,"mode")=="file")
    local f=assert(io.open(path,"rb"));local b=f:read(n+1);assert(f:close());return b
end
local function create(path,b)
    local a,_,errno=stat(path);assert(not a and errno==2,"file already exists or unknown")
    local f=assert(io.open(path,"wb"));assert(f:write(b));assert(f:close())
end
local function missing(path)
    local a,_,errno=stat(path);return not a and errno==2
end
print("KSD - TESTE ISOLADO DE GRAVACAO")
assert(lfs.mkdir(dir),"pasta de teste ja existe ou nao pode ser criada")
local initial=assert(stat(dir))
local lock
local passed=0
local function step(name,f)
    assert(f()==true,name);passed=passed+1;print("OK: "..name)
end
local ok,err=pcall(function()
    create(lockPath,marker)
    lock=Lock.new(lockPath,lfs)
    lock.withLock(function()
        local function held()return lock.held()end
        local function put(b)return Put.put(target,b,lfs,held)end
        local large=string.rep("0123456789abcdef",8192)
        step("Criacao e sincronizacao",function()return put("first") and read(target,5)=="first" and missing(temp)end)
        step("Substituicao de 128 KiB",function()return put(large) and read(target,#large)==large and missing(temp)end)
        step("Nova substituicao",function()return put(marker) and read(target,#marker)==marker and missing(temp)end)
        step("Rejeicao sem bloqueio",function()
            return not pcall(Put.put,target,"wrong",lfs,function()return false end) and read(target,#marker)==marker and missing(temp)
        end)
        step("Residuo anterior preservado",function()
            create(temp,"interrupted")
            local success=pcall(put,"wrong")
            assert(not success and read(temp,11)=="interrupted" and read(target,#marker)==marker)
            return os.remove(temp)==true
        end)
        step("Interrupcao antes da troca",function()
            local calls=0
            local function lost()calls=calls+1;return calls<4 and held()end
            local success=pcall(Put.put,target,"wrong",lfs,lost)
            assert(not success and read(target,#marker)==marker and lfs.symlinkattributes(temp,"mode")=="file")
            return os.remove(temp)==true
        end)
        step("Retomada e conteudo final",function()return put("finished") and read(target,8)=="finished" and missing(temp) and read(lockPath,#marker)==marker end)
    end)
end)
if lock then pcall(lock.release) end
-- On failure keep scratch as evidence. Never recursively remove a directory.
local cleaned=false
if ok then
    local now=stat(dir)
    if now and now.mode=="directory" and now.dev==initial.dev and now.ino==initial.ino and
       lfs.symlinkattributes(target,"mode")=="file" and lfs.symlinkattributes(lockPath,"mode")=="file" and missing(temp) then
        cleaned=os.remove(target)==true and os.remove(lockPath)==true and lfs.rmdir(dir)==true
    end
else print("INCONCLUSIVO: "..tostring(err)) end
print(cleaned and "OK: pasta temporaria removida" or "INCONCLUSIVO: pasta de teste preservada ou limpeza incompleta")
print("Resultado: "..passed.."/7. Nao autoriza instalacao.")
if not ok or not cleaned or passed~=7 then os.exit(1) end

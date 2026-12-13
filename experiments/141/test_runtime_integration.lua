-- Host exercise of path and historical verifier contracts.
-- No device access; never runs the original service or writes OTA state.
local lfs=require("lfs")
local Paths=dofile("experiments/141/runtime_paths.lua")
local Auth=dofile("experiments/141/historical_lua.lua")
local root=assert(arg[1]);assert(root:match("^/tmp/ksd%-runtime%."))
local repo=lfs.currentdir()
local function read(p)
    local f=assert(io.open(p,"rb"));local b=f:read("*a");assert(f:close());return b
end
local raw=read("ksd-manifest.txt")
local sig=read("ksd-manifest.sig")
local pub=read("ksd_public.pem")
local A="d414a81f6dd5a5b46f44c64c4c41a6a1ff6095ff4facb8270354d9cad4a71eb2"
local st={highest=12,active=A}
local expiry=1799712000
local function put(p,b)local f=assert(io.open(p,"wb"));assert(f:write(b));assert(f:close())end
-- OpenSSL real RSA fixture on host; paths in mktemp test directory only.
-- Not an ARM crypto adapter and not a signing operation.
local function crypto(msg,signature,payload)
    assert(payload=="")
    put(root.."/manifest",msg);put(root.."/sig",signature);put(root.."/pub.pem",pub)
    local a,b,c=os.execute("openssl dgst -sha256 -verify "..root.."/pub.pem -signature "..root.."/sig "..root.."/manifest >/dev/null 2>&1")
    return (a==0 or (a==true and (c==nil or c==0))) and 1 or 0
end
for _,dir in ipairs({"settings","settings/ksd-ota-release-v1","plugins","plugins/digitalclock.koplugin","plugins/ksd_ota_validacao.koplugin"})do assert(lfs.mkdir(root.."/"..dir))end
local storage={getSettingsDir=function()return "./settings"end,getFullDataDir=function()return root end}
assert(lfs.chdir(root))
local r,s=Paths.resolve(storage,lfs,root)
assert(r==root and s==root.."/settings/ksd-ota-release-v1")
storage.getSettingsDir=function()return root.."/settings"end
assert(Paths.resolve(storage,lfs,root)==root)
for _,bad in ipairs({"settings","../settings",root.."/settings/",root.."/other",root.."/./settings"})do
    storage.getSettingsDir=function()return bad end
    assert(not pcall(Paths.resolve,storage,lfs,root))
end
storage.getSettingsDir=function()return "./settings"end
assert(lfs.chdir(repo))
assert(not pcall(Paths.resolve,storage,lfs,root))
storage.getSettingsDir=function()return root.."/settings"end
storage.getFullDataDir=function()return "/unexpected"end
assert(not pcall(Paths.resolve,storage,lfs,root))
storage.getFullDataDir=function()return root end
assert(os.rename(root.."/settings",root.."/settings-real"))
assert(lfs.link(root.."/settings-real",root.."/settings",true))
assert(not pcall(Paths.resolve,storage,lfs,root))
assert(os.remove(root.."/settings"))
assert(os.rename(root.."/settings-real",root.."/settings"))
for _,t in ipairs({expiry-1,expiry,expiry+86400})do
    local m=Auth.review(raw,sig,st,t,crypto)
    assert(m.seq==13 and m.version=="1.4.0" and m.timeStatus==(t<expiry and "valid" or "expired"))
end
local function rejected(msg,s,base,t)
    assert(not pcall(Auth.review,msg,s,base,t,crypto))
end
rejected(raw:gsub("1799712000","1799712001"),sig,st,expiry)
rejected(raw,sig:sub(1,-2),st,expiry)
rejected(raw,string.rep("x",384),st,expiry)
rejected(raw,sig,{highest=13,active=A},expiry)
rejected(raw,sig,{highest=12,active=string.rep("a",64)},expiry)
rejected(raw,sig,st,1797033599)
rejected(raw,sig,st,expiry-45*86400-1)
rejected(raw.."unknown=x\n",sig,st,expiry)
print("OK: KOReader paths: relative/absolute, 8 rejections; Lua historical review: real signed V1.4.0 fixture, 8 rejections; no device writes")

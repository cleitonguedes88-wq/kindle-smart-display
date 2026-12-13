local ok,err=pcall(require,"setupkoenv")
if not ok then print("KSD PROBE: setupkoenv indisponivel");return end
local ffi=require("ffi")
local lfs=require("libs/libkoreader-lfs")
local ports={
    arch=function()return ffi.arch end,
    os=function()return ffi.os end,
    cwd=function()return lfs.currentdir()end,
    mode=function(path)return lfs.symlinkattributes(path,"mode")end,
    read=function(path,n)local f=assert(io.open(path,"rb"));local b=f:read(n+1);f:close();return b end,
    exe=function()return lfs.attributes("/proc/self/exe")end,
    flockSymbol=function()
        ffi.cdef[[int flock(int fd, int operation);]]
        return ffi.C.flock~=nil -- symbol check only, no lock acquisition
    end,
    hash=function(s)return cryptoTest(nil,nil,s)end,
    verify=function(m,s)return cryptoTest(m,s,"")end,
}
print("KSD PROBE - somente leitura - V1.4.0")
local count=0
for _,item in ipairs(run(ports))do
    print((item.ok and "OK: " or "INCONCLUSIVO: ")..item.name)
    if item.ok then count=count+1 end
end
print("Resultado: "..count.."/12. Nao autoriza instalacao.")

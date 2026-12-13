-- KSD read-only compatibility probe. Standalone process, not a plugin.
-- No writes, downloads, device settings, or invocation of OTA operations.
local ROOT="/mnt/us/koreader"
local ST=ROOT.."/settings/ksd-ota-release-v1"
local SD=ROOT.."/plugins/ksd_ota_validacao.koplugin"
local MAX=1048576
local ACTIVE="6f95bb47ba2873f3b3d2cda3e0027b3933c1c5de991c2669aa8dfe98d5d6c625"
local BACKUP="d414a81f6dd5a5b46f44c64c4c41a6a1ff6095ff4facb8270354d9cad4a71eb2"
local BASE="ec054a70f26dac9fb1e6ef7e86607c5de4f612f85dc69cd0ebf6701f80cb5287"
local OLD="4eab746cf8040714864674cca6f6fd0748340e77d3a6c3971c83e8628132a993"
local function run(p)
    local result={}
    local function test(name,fn)
        local ok,value=pcall(fn)
        result[#result+1]={name=name,ok=ok and value==true}
    end
    local function read(path,limit,regular)
        if regular then
            local parent=path:match("^(.*)/[^/]+$")
            local prefix=""
            for part in parent:gmatch("[^/]+") do
                prefix=prefix.."/"..part
                assert(p.mode(prefix)=="directory")
            end
            assert(p.mode(path)=="file")
        end
        local s=p.read(path,limit)
        assert(type(s)=="string" and #s>0 and #s<=limit)
        return s
    end
    test("ARM / Linux",function() return p.arch()=="arm" and p.os()=="Linux" end)
    test("Diretorio KOReader",function() return p.cwd()==ROOT end)
    test("Boot ID",function()
        local s=read("/proc/sys/kernel/random/boot_id",37,false)
        return #s==37 and s:match("^[0-9a-f]+%-[0-9a-f]+%-[0-9a-f]+%-[0-9a-f]+%-[0-9a-f]+\n$")~=nil and s:sub(9,9)=="-" and s:sub(14,14)=="-" and s:sub(19,19)=="-" and s:sub(24,24)=="-" and s~="00000000-0000-0000-0000-000000000000\n"
    end)
    test("Identidade do processo",function()
        local a=p.exe();return type(a)=="table" and type(a.dev)=="number" and type(a.ino)=="number" and a.ino>0
    end)
    test("Simbolo flock",function() return p.flockSymbol()==true end)
    test("SHA-256 / crypto 57",function()
        return p.hash("abc")=="ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
    end)
    test("Marcador e estado OTA",function()
        return read(ST.."/activated.txt",64,true)=="KSD-OTA-ACTIVATED-V1\n" and
            read(ST.."/state.txt",512,true)=="KSD-STATE-V1\nhighest=13\nactive="..ACTIVE.."\nbackup="..BACKUP.."\npending=-\n"
    end)
    test("Display V1.4.0",function() return p.hash(read(ROOT.."/plugins/digitalclock.koplugin/main.lua",MAX,true))==ACTIVE end)
    test("Backup V1.3.0",function() return p.hash(read(ST.."/backup-main.txt",MAX,true))==BACKUP end)
    test("Base V1.1",function() return p.hash(read(SD.."/baseline.txt",MAX,true))==BASE end)
    test("Servico OTA 5",function() return p.hash(read(SD.."/service.lua",MAX,true))==OLD end)
    test("Assinatura do manifesto local",function()
        local m=read(ST.."/manifest.txt",2048,true)
        local s=read(ST.."/manifest.sig",384,true)
        return #s==384 and p.hash(m)=="2a0411e8e468acad4db969943a659e55bca610fa941bb0c0ed3d2ac9908be6e9" and p.verify(m,s)==1
    end)
    return result
end

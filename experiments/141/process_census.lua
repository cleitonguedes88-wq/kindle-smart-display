-- Read-only Linux process census. No signals, shell, state or device writes.
-- A clear census is NOT a proof of exclusive access: processes can start
-- afterwards; different executables can write OTA files. Keep the reboot
-- and loader barriers and an independent cooperative lock. ARM untested.
local M={}
local function pid(s)
    return type(s)=="string" and #s<=10 and s:match("^[1-9]%d*$")~=nil
end
local function stat(raw)
    if type(raw)~="string" or #raw>8192 then return nil end
    -- comm is parenthesized and may itself contain spaces or parentheses.
    local id,comm,state,rest=raw:match("^([1-9]%d*) %((.*)%) ([A-Za-z]) (.+)$")
    if not pid(id) then return nil end
    local fields={}
    for field in rest:gmatch("%S+") do fields[#fields+1]=field end
    if #fields<19 or not fields[6]:match("^%d+$") or not fields[19]:match("^%d+$") then return nil end
    local flags=tonumber(fields[6])
    if not flags or flags>4294967295 then return nil end
    return {pid=id,comm=comm,state=state,start=fields[19],
        kernel=math.floor(flags/2097152)%2==1}
end
local function identity(x)
    return type(x)=="table" and type(x.dev)=="number" and
        type(x.ino)=="number" and x.ino>0
end
local function same(a,b)
    return identity(a) and identity(b) and a.dev==b.dev and a.ino==b.ino
end
local function readerName(s)
    return s=="reader.lua" or s=="luajit" or s=="luajit2" or s=="koreader"
end
M.parseStat=stat
function M.census(p)
    local self=stat(p.readStat("self"))
    local exe=p.exe("self")
    assert(self and self.state~="Z" and self.state~="X" and identity(exe),"self identity unavailable")
    local conflicts,unknown={},{}
    local function add(t,k) t[k]=true end
    for pass=1,2 do
        local seen={}
        local ids=p.list()
        assert(type(ids)=="table" and #ids<=65536,"process inventory unavailable")
        for _,id in ipairs(ids) do
            assert(pid(id) and not seen[id],"invalid process inventory")
            seen[id]=true
            if id~=self.pid then
                local a=stat(p.readStat(id))
                if not a or a.pid~=id then
                    add(unknown,id)
                elseif a.state~="Z" and a.state~="X" and not a.kernel then
                    local x=p.exe(id)
                    local b=stat(p.readStat(id))
                    if not b or b.pid~=id or a.start~=b.start or a.state~=b.state and (b.state=="Z" or b.state=="X") then
                        add(unknown,id)
                    elseif same(exe,x) or readerName(a.comm) or readerName(b.comm) then
                        add(conflicts,id)
                    elseif not identity(x) then
                        add(unknown,id)
                    end
                end
            end
        end
        assert(seen[self.pid],"self missing from process inventory")
        local current=stat(p.readStat("self"))
        assert(current and current.pid==self.pid and current.start==self.start and same(exe,p.exe("self")),"self changed")
    end
    local function sorted(set)
        local a={}
        for k in pairs(set) do a[#a+1]=k end
        table.sort(a)
        return a
    end
    local c,u=sorted(conflicts),sorted(unknown)
    return {status=#c>0 and "conflict" or (#u>0 and "unknown" or "clear"),
        conflicts=c,unknown=u,exclusiveProven=false}
end
function M.linux(lfs)
    -- Only fixed procfs locations; no caller-selected root or shell command.
    local function path(id,leaf)
        assert(id=="self" or pid(id),"invalid process id")
        return "/proc/"..id.."/"..leaf
    end
    return {
        readStat=function(id)
            local f=io.open(path(id,"stat"),"rb")
            if not f then return nil end
            local raw=f:read(8193)
            f:close()
            return raw
        end,
        exe=function(id)
            -- Follow procfs's kernel-provided exe symlink only.
            local a=lfs.attributes(path(id,"exe"))
            if not a then return nil end
            return {dev=a.dev,ino=a.ino}
        end,
        list=function()
            local ids={}
            for name in lfs.dir("/proc") do
                if pid(name) then ids[#ids+1]=name end
            end
            return ids
        end,
    }
end
return M

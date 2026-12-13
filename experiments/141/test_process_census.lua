local M=dofile("experiments/141/process_census.lua")
local function stat(id,comm,state,flags,start)
    local f={}
    for i=1,25 do f[i]="0" end
    f[6]=tostring(flags or 0);f[19]=start or "10"
    return id.." ("..comm..") "..(state or "S").." "..table.concat(f," ").."\n"
end
local function fixture()
    local d={ids={"10","20","30","40"},stats={self=stat("10","reader.lua"),["20"]=stat("20","other (worker)"),["30"]=stat("30","kernel","I",2097152),["40"]=stat("40","zombie","Z")},exes={self={dev=1,ino=2},["20"]={dev=1,ino=3}}}
    return {list=function()return d.ids end,readStat=function(id)return d.stats[id]end,exe=function(id)return d.exes[id]end},d
end
local p,d=fixture()
assert(M.parseStat(d.stats["20"]).comm=="other (worker)")
assert(M.parseStat(d.stats["30"]).kernel)
assert(M.census(p).status=="clear" and not M.census(p).exclusiveProven)
for _,change in ipairs({
    function(d)d.exes["20"]={dev=1,ino=2}end,
    function(d)d.stats["20"]=stat("20","reader.lua")end,
    function(d)d.stats["20"]=stat("20","luajit")end,
})do
    local p,d=fixture();change(d);local r=M.census(p)
    assert(r.status=="conflict" and r.conflicts[1]=="20" and not r.exclusiveProven)
end
for _,change in ipairs({
    function(d)d.exes["20"]=nil end,
    function(d)d.stats["20"]=nil end,
    function(d)d.stats["20"]="garbage"end,
    function(d)d.stats["20"]=stat("21","other")end,
})do
    local p,d=fixture();change(d);local r=M.census(p)
    assert(r.status=="unknown" and r.unknown[1]=="20" and not r.exclusiveProven)
end
p,d=fixture();local original=p.readStat;local reads=0
p.readStat=function(id)if id=="20"then reads=reads+1;if reads==2 then return stat("20","other","S",0,"11")end end;return original(id)end
assert(M.census(p).status=="unknown")
p,d=fixture();d.ids={"20"};assert(not pcall(M.census,p))
p,d=fixture();d.ids={"10","10"};assert(not pcall(M.census,p))
p,d=fixture();d.exes.self=nil;assert(not pcall(M.census,p))
print("OK: process census model: executable and name conflicts, missing data, PID reuse, kernel/zombie distinction, never proves exclusivity")

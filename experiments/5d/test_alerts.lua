
local record="202612131000\t202612141800\tChuva intensa\tPerigo\tRiscos\tInstruções"
local items,count=decodeAlertPayload("OK\t1\n"..record)
assert(items and count==1 and #items==1)
items,count=decodeAlertPayload("OK\t0");assert(items and #items==0 and count==0)
items,count=decodeAlertPayload("OK\t4\n"..record.."\n"..record.."\n"..record);assert(#items==3 and count==4)
local empty="202612131000\t202612141800\tChuva\tPerigo\t\t"
assert(decodeAlertPayload("OK\t1\n"..empty))
local bad={
    "OK\t0garbage","OK\t0\n","OK\t1","OK\t0\n"..record,
    "OK\t1\n"..record.."\n","OK\t2\n"..record,
    "OK\t4\n"..record.."\n"..record.."\n"..record.."\n"..record,
    "OK\t1\n"..record:gsub("202612131000","202602301000"),
    "OK\t1\n"..record:gsub("202612131000","202612132500"),
    "OK\t1\n"..record:gsub("202612141800","202612131000"),
    "OK\t1\n"..record:gsub("Riscos","a\r"),
    "OK\t1\n"..record:gsub("Perigo",string.rep("x",84)),
    "OK\t9999999999","OK\t1\n"..string.rep("a",8192)
}
for i,v in ipairs(bad) do assert(not decodeAlertPayload(v),"accepted invalid "..i) end
assert(not decodeAlertPayload(nil))
print("OK alert records: 4 accepted and 15 rejected cases")

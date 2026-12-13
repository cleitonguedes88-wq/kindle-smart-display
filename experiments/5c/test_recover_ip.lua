
local A,B="001122334455","001122334466"
local route={iface="wlan0",prefix="192.168.1."}
local reg={["1"]={ip="192.168.1.10",mac=A},["2"]={ip="192.168.1.20",mac=B}}
local function good(neighbors,ip)
    local v=assert(magicIPCandidate(reg,1,route,neighbors))
    assert(v.ip==ip and v.mac==A)
end
local function bad(neighbors,r,i)
    assert(not magicIPCandidate(reg,i or 1,r or route,neighbors))
end
good({["192.168.1.15"]=A},"192.168.1.15")
good({["192.168.1.10"]=A},"192.168.1.10")
good({["192.168.1.15"]="00:11:22:33:44:55"},"192.168.1.15")
bad({})
bad({["192.168.1.15"]=B})
bad({["192.168.1.15"]=A,["192.168.1.16"]=A})
bad({["192.168.1.20"]=A})
bad({["192.168.2.15"]=A})
bad({["192.168.1.015"]=A})
bad({["192.168.1.255"]=A})
bad({["192.168.1.15"]=A},route,3)
assert(reg["1"].ip=="192.168.1.10" and reg["2"].ip=="192.168.1.20")
print("OK IP selection: 3 positive, 8 rejected cases; registry unchanged")

-- Read-only historical manifest verifier for experimental Lua integration.
-- Caller must supply the original, pinned cryptoTest closure and clock.
-- This module is NOT the installation verifier and has no write API.
local M={}
local MIN_TIME=1797033600
local MAX=1048576
local function hash(s)
    return type(s)=="string" and #s==64 and not s:find("[^0-9a-f]")
end
function M.review(msg,sig,st,now,cryptoTest)
    assert(type(msg)=="string" and #msg>0 and #msg<=2048,"manifest length")
    assert(type(sig)=="string" and #sig==384,"signature length")
    assert(type(now)=="number" and now==math.floor(now) and now>=MIN_TIME and now<=9999999999,"clock invalid")
    assert(type(st)=="table" and type(st.highest)=="number" and st.highest==math.floor(st.highest) and st.highest>=3 and st.highest<=999999999 and hash(st.active),"state invalid")
    assert(type(cryptoTest)=="function" and cryptoTest(msg,sig,"")==1,"signature invalid")
    -- Same fixed-order grammar and numeric bounds as original OTA 5.
    local seq,version,expiry,size,sha,basehash=msg:match("^KSD%-OTA%-RELEASE%-V1\nproject=kindle%-smart%-display\nchannel=stable\nsequence=(%d+)\nversion=(%d+%.%d+%.%d+)\nexpires=(%d+)\nsize=(%d+)\nsha256=([0-9a-f]+)\nbase_sha256=([0-9a-f]+)\npayload=ksd%-main%.lua\n$")
    assert(seq and #version<=24 and hash(sha) and hash(basehash),"manifest format")
    assert(#seq<=9 and seq:match("^[1-9]%d*$"),"sequence format")
    local n=tonumber(seq)
    assert(n<=999999999 and n>st.highest,"sequence invalid")
    assert(#expiry<=10 and #size<=7,"numeric field invalid")
    local exp,bytes=tonumber(expiry),tonumber(size)
    assert(exp>=MIN_TIME and exp-now<=45*86400,"expiry invalid")
    assert(bytes>0 and bytes<=MAX,"payload size")
    assert(basehash==st.active and sha~=st.active,"base incompatible")
    return {seq=n,version=version,expiry=exp,size=bytes,sha=sha,base=basehash,
            timeStatus=exp<=now and "expired" or "valid"}
end
return M

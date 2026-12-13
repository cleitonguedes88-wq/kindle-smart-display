local DigitalClock={}
local active
local function privateMagicIP(ip)
    if type(ip)~="string" then return nil end
    local a,b,c,d=ip:match("^(%d+)%.(%d+)%.(%d+)%.(%d+)$")
    if not a or tonumber(d)<1 or tonumber(d)>254 then return nil end
    return ip
end
local function magicMAC(m)return type(m)=="string" and #m==12 and m or nil end
local function magicSubnet()return active.route end
local function magicARP()return active.arp end
local function queryMagicState(ip,limit)
    active.queries[#active.queries+1]={ip,limit}
    if active.hook then active.hook(active)end
    active.now=active.now+limit
    if active.arp[ip] then return {model=0x33}end
end
local function require(n)assert(n=="socket");return {gettime=function()return active.now end}end
local InfoMessage={new=function(_,v)return v end}
local UIManager={
    show=function(_,v)active.message=v.text end,
    scheduleIn=function(_,delay,fn)active.scheduled=fn end,
    unschedule=function()active.scheduled=nil end
}
function DigitalClock:_cancelMagicRefresh()end
function DigitalClock:_cancelMagicScan()self:_cancelMagicTCPScan()end
function DigitalClock:_cancelMagicTCPScan()self.magic_tcp_poll=nil;self.scheduled=nil end
function DigitalClock:_magicVisible()return self.visible end
function DigitalClock:_magicOnline()return self.online end
function DigitalClock:_resetReturnTimer()end
function DigitalClock:_panelRedraw()end
function DigitalClock:_showMagicWizard(results,route)self.wizard=results end

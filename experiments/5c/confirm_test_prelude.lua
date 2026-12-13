local DigitalClock={}
local active
local function magicSubnet()return active.route end
local function magicARP()return active.arp end
local function queryMagicState(ip,limit)
    active.reads=active.reads+1
    if active.hook then active.hook(active) end
    return {model=0x33}
end
local function magicPowerIdentity(e)
    return active.arp[e.ip]==e.mac or nil,"MAC não confirmado"
end
local InfoMessage={new=function(_,v)return v end}
local UIManager={show=function(_,v)active.shown=v end}
local function require(n)assert(n=="ui/widget/buttondialog");return {new=function(_,v)return v end}end
function DigitalClock:_cancelMagicRefresh()end
function DigitalClock:_cancelMagicScan()self:_closeMagicWizard()end
function DigitalClock:_resetReturnTimer()end
function DigitalClock:_cancelReturnTimer()end
function DigitalClock:_magicVisible()return self.visible end
function DigitalClock:_magicOnline()return self.online end
function DigitalClock:_closeMagicWizard()self.magic_wizard=nil end
function DigitalClock:_startMagicRefresh()self.refreshed=true end
function DigitalClock:_saveMagicRegistry(i,e)
    self.saves=self.saves+1
    if self.failSave then return false end
    self.magic_registry[tostring(i)]=e;return true
end

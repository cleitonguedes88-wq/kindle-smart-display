local DigitalClock={}
local MAGIC_SCENE_NAMES={"Relaxar"}
local function magicMAC(x)return x end
local function cleanMagicScenes(x)return x end
local function magicSceneMatches(s,t)return s and s.on==t.on and (not t.on or s.r==t.r) end
local context
local function magicSceneRead(e)
    context.reads=context.reads+1
    if context.hook then context.hook(context,e) end
    if context.failRead==context.reads then return nil,"timeout" end
    local s=context.real[e.mac]
    return s and {on=s.on,r=s.r}
end
local function sendMagicPower(e,want)
    context.sends[#context.sends+1]="power:"..e.mac
    if context.failSend==#context.sends then return nil,"falha" end
    context.real[e.mac].on=want;return true
end
local function sendMagicBrightness(e,want)
    context.sends[#context.sends+1]="rgb:"..e.mac
    if context.failSend==#context.sends then return nil,"falha" end
    context.real[e.mac].r=want.r;return true
end
local function require(n)assert(n=="socket");return {sleep=function()end}end
function DigitalClock:_magicVisible()return true end
function DigitalClock:_magicOnline()return self.online end
function DigitalClock:_applyMagicReading(i,s)self.lights[i].on=s and s.on end
function DigitalClock:_invalidateMagicStates()for _,l in ipairs(self.lights)do l.on=nil end end
function DigitalClock:_magicSceneNotice(s)self.notice=s end

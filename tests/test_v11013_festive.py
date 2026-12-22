"""Christmas clock: actual painter, frame isolation, selection and lifecycle."""
from pathlib import Path
p=Path(__file__).parent
s=(p/'test_v11012_settings_preview.py').read_text()
# Reuse the earlier actual-painter harness, but compare against the signed base.
s=s.replace('ksd-main-v11011.lua','ksd-main-v11012.lua')
s=s.replace('re.search(r"^local CLOCK_CARD=.+$",src,re.M).group(),','re.search(r"^local CLOCK_CARD=.+$",src,re.M).group(),re.search(r"^local FESTIVE_CARD=.+$",src,re.M).group(),')
s=s.replace('fn(src,"_paintDisplay",False),fn(src,"_paintMagicControls",False),fn(src,"onPanelTap",False)', 'section("local FESTIVE_ART={","function DigitalClock:_paintDisplay"),fn(src,"_paintDisplay",False),fn(src,"_paintMagicControls",False),fn(src,"onPanelTap",False)')
# The existing two-card picker uses the same 3 theme data in both painter versions.
# Run the prior full interaction and geometry checks then the new checks.
i=s.index('runner = next(') if 'runner = next(' in s else s.index('runner=next(')
s=s[:i]+'''
parts += [fn(src,n,False) for n in ("_festiveVisible","_cancelFestiveAnimation","_syncFestiveAnimation","_dirtyTimedRegion","_cancelPanelCleanup","_schedulePanelCleanup","_panelRedraw","_updateClockDigits","_selectTheme","_updateClockRegions","setupAutoRefreshTime")]
parts += [r"""
local function afterHeader(bb,h)
    local out={}
    for _,row in ipairs(bb.calls) do
        local _,x,y,w,rh=row:match("^([^\\t]+)\\t([^\\t]+)\\t([^\\t]+)\\t([^\\t]+)\\t([^\\t]+)")
        if tonumber(y)>=math.floor(108*h/758) then out[#out+1]=row end
    end
    return table.concat(out,"\\n")
end
local scheduled={}
function UIManager:scheduleIn(delay,cb) assert(not scheduled[cb],"duplicate callback");scheduled[cb]=delay end
function UIManager:unschedule(cb) scheduled[cb]=nil end
local top
function UIManager:getTopmostVisibleWidget()return top end
local function run(cb)
    assert(scheduled[cb]==2,"wrong animation interval")
    scheduled[cb]=nil;cb()
end
local function cancelAll()
    scheduled={};dirty={}
end
for _,wh in ipairs({{1024,758},{758,560},{768,576},{1280,960}}) do
    local d=make(wh[1],wh[2]);d.preview.theme="natalino";d.page=1
    d.festive_phase=0
    local a=render(d,false,false);assert(contains(a,"Feliz Natal"))
    d.festive_phase=1;local b=render(d,false,false)
    assert(serialized(a)~=serialized(b),"phase must visibly differ")
    assert(afterHeader(a,wh[2])==afterHeader(b,wh[2]),"non-decoration area changed")
    assert(serialized(b)==serialized(render(d,true,false)),"night painter must invert same frame")
    d.hasAlert=true;local alert=render(d,false,false);assert(contains(alert,"Feliz Natal"));assert(d.alert_hit and d.alert_hit[2]==540)
    d.hasAlert=false
    for page=2,6 do
        cfg(d,page);d.preview.theme="classic";local cl=render(d,false,false)
        d.preview.theme="natalino";local nat=render(d,false,false)
        assert(serialized(cl)==serialized(nat),"Natalino changed interior page "..page)
    end
    -- The right navigation arrow selects the third theme card.
    cfg(d,7);d.festive_picker=true;d.theme_picker_page=5;local menu=render(d,false,false);assert(contains(menu,"Natal") and contains(menu,"Comemorativos"))
    -- Actual touch and actual theme selection.
    d.preview.theme="classic";d.theme_picker_page=4;tap(d,881,658);assert(d.theme_picker_page==5)
    top=d;tap(d,135,470);assert(d.preview.theme=="natalino" and not d.settings_open and d.page==1)
    local cb=d.festive_tick;assert(cb and scheduled[cb]==2);d:_syncFestiveAnimation();assert(d.festive_tick==cb)
    dirty={};local before=d.festive_phase or 0;run(cb);assert(d.festive_phase==1-before and #dirty==1)
    local r=dirty[1].region;assert(r.y==0 and r.w==wh[1] and r.h==math.ceil(108*wh[2]/758))
    dirty={};run(cb);assert(d.festive_phase==before and #dirty==1)
    -- Modal and visibility guard.
    top={};dirty={};run(cb);assert(d.festive_phase==before and #dirty==0)
    top=d;d:onPanelSwipe(nil,{direction="south"});assert(d.settings_open and not d.festive_tick and not scheduled[cb]);dirty={};cb();assert(#dirty==0)
    d:onPanelSwipe(nil,{direction="north"});assert(not d.settings_open and d.festive_tick and d.festive_tick~=cb)
    local current=d.festive_tick;d:onPanelSwipe(nil,{direction="east"});assert(d.page==5 and not d.festive_tick and not scheduled[current])
    d:onPanelSwipe(nil,{direction="west"});assert(d.page==1 and d.festive_tick)
    d.last_digit_time="1223";local n,region=d:_updateClockDigits("1224")
    assert(n==1 and region.y==math.floor(117*wh[2]/758) and region.y+region.h<=math.ceil(568*wh[2]/758))
    d:_selectTheme("classic");assert(not d.festive_tick)
    cfg(d,7);d.festive_picker=true;d.theme_picker_page=1;local pick=render(d,false,false);assert(contains(pick,"Ano-Novo"))
    tap(d,135,250);assert(d.preview.theme=="reveillon" and d.normal_theme=="classic" and d.festive_tick)
    d.festive_phase=0;local r0=render(d,false,false);assert(contains(r0,"Feliz Ano Novo"))
    d.festive_phase=1;local r1=render(d,false,false);assert(serialized(r0)~=serialized(r1))
    assert(afterHeader(r0,wh[2])==afterHeader(r1,wh[2]))
    assert(serialized(r1)==serialized(render(d,true,false)))
    for page=2,6 do
        cfg(d,page);d.preview.theme="classic";local cl=render(d,false,false)
        d.preview.theme="reveillon";local rv=render(d,false,false);assert(serialized(cl)==serialized(rv))
    end
    d:_selectTheme("editorial");assert(not d.festive_tick)
    d:_clearPainterCache();assert(active==0)
    cancelAll()
    print("OK "..wh[1].."x"..wh[2]..": two graphic frames only in header; themes, touches, weather/alerts, night, cancellation")
end
-- Cache both original bitmap strips independently and release them exactly once.
local alloc,freed=0,0
Blitbuffer.TYPE_BB8=1
function Blitbuffer.new(w,h,_)
    alloc=alloc+1;assert(w==1024 and h==108)
    local v={w=w,h=h}
    function v:fill()end
    function v:paintRect(x,y,w,h,c)assert(x>=0 and y>=0 and x+w<=self.w and y+h<=self.h)end
    function v:free()assert(not self.freed);self.freed=true;freed=freed+1 end
    return v
end
local d=make(1024,758);d.visual_painter_cache={texts={}}
local bb={}
function bb:blitFrom(art,x,y,sx,sy,w,h)assert(not art.freed and w==1024 and h==108)end
for _=1,100 do
    for phase=0,1 do paintFestiveArt(bb,0,0,1024,758,d.visual_painter_cache,phase,function()error("unexpected fallback")end)end
end
assert(alloc==2 and freed==0);d:_clearPainterCache();assert(freed==2)
Blitbuffer.new=nil;Blitbuffer.TYPE_BB8=nil
print("OK bounded art cache: two allocations for 200 renders, both freed")
"""]
# Verify direct hooks for suspend/close and initial session setup.
assert 'self.return_suspended = true\\n        if self.festive_tick then self:_cancelFestiveAnimation() end' in src
assert 'self.panel_open = false\\n        if self.festive_tick then self:_cancelFestiveAnimation() end' in src
assert 'if self.preview and self:_themeSpec().festive then self:_syncFestiveAnimation() end' in src
''' +s[i:]
# No baseline selector card for third theme in earlier painter, but current test still compares other pages.
exec(compile(s,str(p/'test_v11012_settings_preview.py'),'exec'),{"__file__":str(p/'test_v11012_settings_preview.py')})

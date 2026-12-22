"""All 19 animated clocks, grouped picker and private local birthday dates."""
from pathlib import Path
import re, subprocess, tempfile, shutil
p=Path(__file__).parent
src=(p.parent/'ksd-main.lua').read_text()
old=(p/'test_v11012_settings_preview.py').read_text()
old=old.replace('re.search(r"^local CLOCK_CARD=.+$",src,re.M).group(),','re.search(r"^local CLOCK_CARD=.+$",src,re.M).group(),re.search(r"^local FESTIVE_CARD=.+$",src,re.M).group(),')
old=old.replace('fn(src,"_paintDisplay",False),fn(src,"_paintMagicControls",False),fn(src,"onPanelTap",False)','section("local FESTIVE_ART={","function DigitalClock:_paintDisplay"),fn(src,"_paintDisplay",False),fn(src,"_paintMagicControls",False),fn(src,"onPanelTap",False)')
# Retain the real painter, simulated widget metrics, and touch handler.
start=old.index('for _,wh in ipairs({{1024,758}')
tail=old.index("runner=next(",start)
s=old[:start]+r"""
local function afterHeader(bb,h)
    local out={}
    for _,row in ipairs(bb.calls) do
        local _,x,y,w,rh=row:match("^([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)")
        if tonumber(y)>=math.floor(108*h/758) then out[#out+1]=row end
    end
    return table.concat(out,"\n")
end
function DigitalClock:_showBirthdayDialog(id)self.date_edit=id end
function DigitalClock:_selectTheme(id)self.selected=id;return true end
local event_count=0
assert(#SEASONAL_THEMES==19 and #KSD_THEMES==21)
for _,wh in ipairs({{1024,758},{758,560},{768,576},{1280,960}}) do
    local d=make(wh[1],wh[2]);d.normal_theme="classic"
    -- Synthetic, non-personal test dates. Missing entries must not activate.
    d.birthdays={brother={month=3,day=2},fatherb={month=6,day=3},self={month=8,day=4},motherb={month=10,day=31}}
    cfg(d,7);d.festive_picker=false
    local menu=render(d,false,false)
    assert(contains(menu,"Temas") and contains(menu,"Comemorativos"));checkText(menu,"normal picker")
    tap(d,500,546);assert(d.festive_picker and d.theme_picker_page==1)
    for page=1,5 do
        assert(d.theme_picker_page==page)
        local bb=render(d,false,false)
        assert(contains(bb,"Comemorativos") and contains(bb,page.." / 5"))
        checkText(bb,"festive picker "..page)
        assert(serialized(bb)==serialized(render(d,true,false)))
        if page==1 then
            tap(d,890,550);assert(d.date_edit=="brother")
            tap(d,100,260);assert(d.selected=="reveillon")
        end
        tap(d,881,666)
    end
    assert(d.theme_picker_page==5);tap(d,135,666);assert(d.theme_picker_page==4)
    tap(d,512,666);assert(not d.festive_picker and d.theme_picker)
    tap(d,512,672);assert(not d.theme_picker and d.settings_open)
    -- Compare the two raster phases and all unrelated pages for ALL registered themes.
    for _,event in ipairs(SEASONAL_THEMES) do
        cfg(d,1);d.preview.theme=event.id;d.festive_phase=0
        local a=render(d,false,false);assert(contains(a,themeSpec(event.id).description))
        checkText(a,event.id)
        d.festive_phase=1;local b=render(d,false,false)
        assert(serialized(a)~=serialized(b),"no animation: "..event.id)
        assert(afterHeader(a,wh[2])==afterHeader(b,wh[2]),"changed clock exterior: "..event.id)
        assert(serialized(b)==serialized(render(d,true,false)))
        for page=2,6 do
            cfg(d,page);d.preview.theme="classic";local cl=render(d,false,false)
            d.preview.theme=event.id;local festive=render(d,false,false)
            assert(serialized(cl)==serialized(festive),"unexpected change: "..event.id.."/"..page)
        end
    end
    event_count=event_count+19
    d:_clearPainterCache();assert(active==0)
    print("OK: all 19 clock themes, 5 picker pages and actual hit areas at "..wh[1].."x"..wh[2])
end
assert(event_count==76)
'''] 
"""+old[tail:]
exec(compile(s,str(p/'test_v11012_settings_preview.py'),'exec'),{"__file__":str(p/'test_v11012_settings_preview.py')})

# Test calendar and persistence without the graphical mock.
start=src.index('local KSD_THEMES=')
end=src.index('local function civilDateKey',start)
calendar=src[start:end]+r'''
local function d(y,m,day) return {year=y,month=m,day=day} end
local sample={brother={month=3,day=8},fatherb={month=5,day=1},self={month=2,day=29},motherb={month=10,day=31}}
assert(seasonalThemeForDate(d(2027,3,7),sample)==nil)
assert(seasonalThemeForDate(d(2027,3,8),sample)=="brother")
assert(seasonalThemeForDate(d(2027,10,30),sample)==nil)
assert(seasonalThemeForDate(d(2027,10,31),sample)=="motherb")
assert(seasonalThemeForDate(d(2027,11,1),sample)==nil)
assert(seasonalThemeForDate(d(2027,10,31),{})=="halloween")
assert(seasonalThemeForDate(d(2027,2,27),sample)==nil)
assert(seasonalThemeForDate(d(2028,2,29),sample)=="self")
assert(parseBirthday("29/02").day==29 and parseBirthday("31/04")==nil)
assert(parseBirthday("22/13")==nil and parseBirthday("12/02/2000")==nil)
assert(not validBirthday({month=0/0,day=1}) and not validBirthday({day="3",month=5}))
local settings=birthdaySettings({unknown={month=5,day=1},brother={month=3,day=4},fatherb={month=6,day=31}})
assert(settings.unknown==nil and settings.fatherb==nil and settings.brother.day==4)
local expected={{2027,2,9,3,28,5,9,8,8},{2028,2,29,4,16,5,14,8,13},{2029,2,13,4,1,5,13,8,12}}
for _,a in ipairs(expected) do
    local y=a[1]
    local m,e=carnivalDate(y);assert(m==a[2] and e==a[3])
    m,e=easterDate(y);assert(m==a[4] and e==a[5])
    m,e=secondSunday(y,5);assert(m==a[6] and e==a[7])
    m,e=secondSunday(y,8);assert(m==a[8] and e==a[9])
end
for y=2027,2050 do
    for _,event in ipairs(SEASONAL_THEMES) do
        if not event.birthday then
            local m,day=eventDate(event,y,{})
            local dt=d(y,m,day)
            assert(seasonalThemeForDate(dt,{})==event.id)
            local eve=nextCivil(dt,-1)
            local tomorrow=nextCivil(dt,1)
            local label=festiveDateLabel(event,eve,{})
            if event.id=="natalino" then
                assert(seasonalThemeForDate(eve,{})==event.id and label=="24 e 25 de")
            else
                assert(seasonalThemeForDate(eve,{})~=event.id and label==day.." de")
            end
            assert(seasonalThemeForDate(tomorrow,{})~=event.id)
        end
    end
end
print("OK: all public dates 2027–2050, leap years, local birthdays, validation and priorities")
'''
runner=next(shutil.which(x) for x in ("luajit","texlua","lua") if shutil.which(x))
with tempfile.TemporaryDirectory() as tmp:
 f=Path(tmp)/'events.lua';f.write_text(calendar);subprocess.run([runner,str(f)],check=True,timeout=20)

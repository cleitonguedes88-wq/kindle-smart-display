"""Classic lighting reference geometry, actual painter preview, and touch/refresh regression."""
from pathlib import Path
import re, shutil, subprocess, tempfile, os
root=Path(__file__).resolve().parents[1]
src=(root/"ksd-main.lua").read_text()
old=(root/"ksd-main-v11012.lua").read_text()
def fn(source,name,local=True):
    p=("local function " if local else "function DigitalClock:")+name
    m=re.search(r"^"+re.escape(p)+r"\([^\n]*\)\n.*?^end[ \t]*$",source,re.M|re.S)
    assert m,name
    return m.group()
def section(start,end):
    return src[src.index(start):src.index(end,src.index(start))]
parts=[r'''
local DigitalClock={}
local Geom={new=function(_,v)return v end}
local Blitbuffer={COLOR_WHITE=255,COLOR_BLACK=0,Color8=function(n)return n end}
local TextWidget={}
local active,peak=0,0
local preview_metrics={}
local metrics_path=os.getenv("KSD_FONT_METRICS")
if metrics_path then preview_metrics=dofile(metrics_path) end
function TextWidget:new(t)
    active=active+1;peak=math.max(peak,active)
    function t:getSize()
        local key=self.text.."|"..self.face.."|"..(self.bold and 1 or 0)
        if preview_metrics[key] then return preview_metrics[key] end
        -- Portable approximation of geometric sans proportional glyph metrics.
        local n=0;for _ in self.text:gmatch("[^\128-\191]") do n=n+1 end
        return {w=math.ceil(n*self.face*.59),h=math.ceil(self.face*1.12)}
    end
    function t:free() assert(not self.freed);self.freed=true;active=active-1 end
    function t:paintTo(bb,x,y)
        assert(not self.freed);local m=self:getSize()
        bb:record("T",x,y,m.w,m.h,self.fgcolor,self.text,self.face,self.bold and 1 or 0)
    end
    return t
end
local function ksdFace(sz,bold)return sz,bold end
local WEATHER_RETRY=300
local WEATHER_CITY="São Paulo"
local PAINTER_TEXT_LIMIT=32
local UIManager={}
local dirty={}
function UIManager:setDirty(_,mode,region) dirty[#dirty+1]={mode=mode,region=region} end
''',section("local KSD_THEMES=","local function defaultPreferences()"),
fn(src,"defaultPreferences"),fn(src,"weatherDescription"),section("local ICONS =","local function weatherIcon"),fn(src,"weatherIcon"),
re.search(r"^local CLOCK_CARD=.+$",src,re.M).group(),
re.search(r"^local MAGIC_SCENE_NAMES=.+$",src,re.M).group(),
section("local SETTINGS_LAYOUT=","function DigitalClock:_redrawMagicReadings"),
"local d0,q0=MAGIC_LAYOUT.device,MAGIC_LAYOUT.scene; MAGIC_LAYOUT.classic_scene={x=q0.x,y=d0.y+2*d0.step,w=q0.w,step=q0.step,h=d0.h}",
fn(src,"cachedPanelText"),fn(src,"panelPainter"),re.search(r"^local function unit.*$",src,re.M).group(),
fn(src,"iconFor"),re.search(r"^local function labelFor.*$",src,re.M).group(),fn(src,"weekday"),fn(src,"panelGray"),
fn(src,"_clearPainterCache",False),fn(src,"_weatherPresentationStale",False),fn(src,"_redrawMagicReadings",False),
fn(src,"_wolStatus",False),fn(src,"_wolVisible",False),
fn(src,"magicControlLayout"),fn(old,"_paintDisplay",False),fn(old,"_paintMagicControls",False),
fn(src,"paintTo",False),"local oldPaint,oldModal=DigitalClock._paintDisplay,DigitalClock._paintMagicControls",
fn(src,"_paintDisplay",False),fn(src,"_paintMagicControls",False),fn(src,"onPanelTap",False),
r'''
local newPaint,newModal=DigitalClock._paintDisplay,DigitalClock._paintMagicControls
local originalPainter=panelPainter
local roundCalls={}
panelPainter=function(...)
    local rect,frame,text,icon,dot,roundfill,outline,tallDigit=originalPainter(...)
    return rect,frame,text,icon,dot,function(x,y,w,h,r,b)
        roundCalls[#roundCalls+1]={x=x,y=y,w=w,h=h}
        return roundfill(x,y,w,h,r,b)
    end,outline,tallDigit
end
local epoch=os.time{year=2026,month=12,day=21,hour=12,min=44,sec=0}
local origdate=os.date
os.time=(function(old) return function(t) if t then return old(t) end;return epoch end end)(os.time)
os.date=function(fmt,t) return origdate(fmt,t or epoch) end
function DigitalClock:_weatherInterval()return 1800 end
function DigitalClock:_wifiConnected()return self.preview.wifi end
function DigitalClock:_wifiState()return self.preview.wifi end
function DigitalClock:_alertsStale()return false end
function DigitalClock:_alertStatus()return "Ativado" end
function DigitalClock:_getDateString() return "segunda-feira, 21 de dezembro de 2026","calendar" end
function DigitalClock:_activeAlerts() return self.hasAlert and {{1,2,"Tempestade","Perigo Potencial"}} or {} end
function DigitalClock:_solarTimes()return 320,1131 end
function DigitalClock:_preferencesStatus()return "Não salvo · Toque para tentar" end
function DigitalClock:_magicVisible()return self.panel_open and self.page==2 and not self.settings_open end
local function make(w,h)
    local f={current={[2]="27",[3]="2",[4]="21",[5]="29",[6]="28",[7]="73",[8]="12",[10]="1"},hourly={},daily={}}
    for i=0,7 do f.hourly[#f.hourly+1]={1,origdate("%Y-%m-%dT%H:00",epoch+i*3600),tostring(27-i%4),tostring(i%4),i<6 and "1" or "0"} end
    for i=0,6 do f.daily[#f.daily+1]={1,origdate("%Y-%m-%d",epoch+i*86400),tostring(21-i%3),tostring(29+i%2),tostring(i%4),tostring(20+i*10)} end
    return setmetatable({panel_open=true,[1]=true,dimen={w=w,h=h},page=1,
        forecast=f,forecast_stamp=epoch,preview=defaultPreferences(),persistence={},
        powerd={getCapacity=function()return 100 end},frontlight_percent=10,scene=1,
        lights={{name="Cabeceira",on=true,level=30},{name="Mesa",on=false},{name="Parede",status="Sem resposta"}},
        wol_device={mac="001122334455",ip="192.168.0.7"},wol_status="Ligado",magic_status="Estados atualizados"}, {__index=DigitalClock})
end
local function render(d,night,baseline)
    DigitalClock._paintDisplay=baseline and oldPaint or newPaint
    DigitalClock._paintMagicControls=baseline and oldModal or newModal
    d:_clearPainterCache()
    d.night_active=night;roundCalls={}
    local bb={calls={},texts={},inversion=0}
    function bb:record(kind,x,y,w,h,c,txt,sz,bold)
        assert(x>=0 and y>=0 and x+w<=d.dimen.w and y+h<=d.dimen.h and w>0 and h>0,
            "out of bounds: "..table.concat({kind,x,y,w,h,txt or ""},","))
        if kind=="T" then self.texts[#self.texts+1]={x=x,y=y,w=w,h=h,txt=txt} end
        local row={kind,x,y,w,h,c,txt or "",sz or 0,bold or 0}
        self.calls[#self.calls+1]=table.concat(row,"\t")
    end
    function bb:paintRect(x,y,w,h,c)self:record("R",x,y,w,h,c)end
    function bb:invertRect(x,y,w,h) assert(x==0 and y==0 and w==d.dimen.w and h==d.dimen.h);self.inversion=self.inversion+1 end
    d:paintTo(bb,0,0)
    assert(d.visual_painter_cache.count<=32)
    assert(bb.inversion==(night and 1 or 0))
    bb.roundcalls=roundCalls
    return bb
end
local function checkText(bb,page)
    for i,a in ipairs(bb.texts) do for j=i+1,#bb.texts do local b=bb.texts[j]
        assert(a.x+a.w<=b.x or b.x+b.w<=a.x or a.y+a.h<=b.y or b.y+b.h<=a.y,
            "text overlap "..page.." : "..a.txt.." / "..b.txt)
    end end
end
local function contains(bb,label)
    for _,v in ipairs(bb.texts) do if v.txt==label then return true end end
end
local labels={{"12:45","Máxima","Mínima"},{"Cabeceira","Mesa","Parede","Grupo","Cenas","Ligar","Desligar","Ativa"},
 {"Clima do dia","Sensação: 28°C","Previsão por horário","27°","Umidade","Vento"},
 {"Previsão semanal","Dia","Condição","Máx.","Mín.","Chuva","Sáb"},
 {"Dispositivos","Acer Nitro 5","Ligado","Ligar","Cadastrar / editar","Verificar estado"},
 {"Configurações","Modo de exibição","Automático","Wi-Fi","Brilho automático","Buscar atualizações","Tema: Editorial"},
 {"Temas","Clássico","Editorial","Selecionado","Voltar às configurações"}}
local function cfg(d,page)
    d.settings_open=page>=6;d.theme_picker=page==7;d.page=(page>=6 and 1 or page)
end
local function serialized(bb)
    local normalized={}
    for _,call in ipairs(bb.calls) do
        local x,y,w,h,c,txt,sz,bold=call:match("^T\t([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)$")
        -- Version text width changes at a major release. Compare its right
        -- edge, vertical bounds, color, font and weight; retain all other calls.
        if txt and (txt:match("^V1%.10%.%d+$") or txt=="V2.0.0") then
            normalized[#normalized+1]=table.concat({"T",tonumber(x)+tonumber(w),y,"VERSION_WIDTH",h,c,"VERSION",sz,bold},"\t")
        else normalized[#normalized+1]=call:gsub("V1%.10%.%d+","V1.10.X") end
    end
    return table.concat(normalized,"\n")
end
local function dump(bb,page)
    local path=os.getenv("KSD_EDITORIAL_DUMP")
    if not path then return end
    local f=assert(io.open(path.."/page"..page..".tsv","w"))
    f:write(table.concat(bb.calls,"\n"),"\n");f:close()
end

local m=MAGIC_LAYOUT.classic
local q,device=m.scene,m.device
assert(q.y==device.y+2*device.step and q.h==device.h)
assert(q.y+q.h==device.y+2*device.step+device.h)
assert(device.x==27 and device.y==248 and device.w==436 and device.step==139 and device.h==122)
assert(q.x==504 and q.w==115 and q.step==126 and q.y==526)
assert(m.group[1].x==504 and m.group[1].y==device.y and m.group[1].h==166)
assert(m.group[2].x+m.group[2].w==997 and q.x+3*q.step+q.w==997)
function DigitalClock:_brightnessActivity()end
function DigitalClock:_handleMagicControlsTap()return false end
function DigitalClock:_resetReturnTimer()end
function DigitalClock:_updateNightTheme()return false end
function DigitalClock:_panelRedraw()end
function DigitalClock:_refreshMagicAfterInteraction()end
function DigitalClock:_cancelWolMonitor()end
function DigitalClock:_showMagicSceneDialog(i)self.tapped=i end
function DigitalClock:_showMagicControls(i)self.control=i or "group" end
function DigitalClock:_toggleMagicPower(i)self.power=i end
function DigitalClock:_controlMagicGroup(action)self.group=action end
local function tap(d,x,y)
    d.tapped=nil;d.control=nil;d.power=nil;d.group=nil
    assert(d:onPanelTap(nil,{pos={x=x*d.dimen.w/1024+(d.dimen.x or 0),y=y*d.dimen.h/758+(d.dimen.y or 0)}}))
end
local function outsideScenes(bb,w,h)
    local out={}
    local left,right=540*w/1024,992*w/1024
    local top,bottom=449*h/758,620*h/758
    for _,call in ipairs(bb.calls) do
        local _,x,y,cw,ch=call:match("^([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)")
        x,y,cw,ch=tonumber(x),tonumber(y),tonumber(cw),tonumber(ch)
        assert(x and y and cw and ch)
        if x+cw<=left or x>=right or y+ch<=top or y>=bottom then out[#out+1]=call end
    end
    return table.concat(out,"\n")
end
for _,wh in ipairs({{1024,758},{758,560},{768,576},{1280,960}}) do
    local w,h=wh[1],wh[2]
    local d=make(w,h)
    for page=1,7 do
        cfg(d,page)
        for _,theme in ipairs({"classic","editorial"}) do
            d.preview.theme=theme
            local a=render(d,false,true);local b=render(d,false,false)
            if page==2 and theme=="classic" then
                -- The *entire* Classic lighting page was approved, not just scenes.
                for i=1,3 do
                    local found=false
                    for _,box in ipairs(b.roundcalls) do
                        if box.x==device.x and box.y==device.y+(i-1)*device.step and box.w==device.w and box.h==device.h then found=true end
                    end
                    assert(found,"device geometry")
                end
                for _,g in ipairs(m.group) do
                    local found=false
                    for _,box in ipairs(b.roundcalls) do if box.x==g.x and box.y==g.y and box.w==g.w and box.h==g.h then found=true end end
                    assert(found,"group geometry")
                end
                -- Record actual outer roundfill rectangles used by the painter.
                for i,item in ipairs(MAGIC_LAYOUT.scenes) do
                    local x=q.x+(i-1)*q.step
                    local found=false
                    for _,box in ipairs(b.roundcalls) do
                        if box.x==x and box.y==q.y and box.w==q.w and box.h==q.h then found=true end
                    end
                    assert(found,"missing aligned outer scene card: "..i)
                    local label=MAGIC_SCENE_NAMES[item.index];local seen=false
                    for _,t in ipairs(b.texts) do if t.txt==label then
                        assert(t.y>=math.floor(q.y*h/758) and t.y+t.h<=math.ceil((q.y+q.h)*h/758),"scene label clipped")
                        seen=true
                    end end
                    assert(seen,"scene label missing: "..label)
                end
                checkText(b,page)
                for _,t in ipairs(b.texts) do
                    local found=false
                    for _,row in ipairs(b.calls) do
                        local k,x,y,ww,hh,c,txt,sz,bold=row:match("^([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]*)\t([^\t]+)\t([^\t]+)$")
                        if k=="T" and txt==t.txt then
                            assert(tonumber(c)<=51,"Low contrast text: "..txt)
                            if txt=="Iluminação" or txt=="Ligar todas" or txt=="Desligar todas" or txt=="Cabeceira" or txt=="Mesa" or txt=="Parede" then
                                assert(tonumber(c)==0 and bold=="1","Primary text must be dark and bold: "..txt)
                            end
                            found=true
                        end
                    end
                    assert(found,"Unrecorded text")
                end
                assert(serialized(b)==serialized(render(d,true,false)),"Night scene paint differs")
            else
                assert(page==7 or serialized(a)==serialized(b),"Unrelated view changed: "..theme.." / "..page)
            end
        end
    end
    d.settings_open=false;d.theme_picker=false;d.page=2
    d.preview.theme="classic"
    for i,item in ipairs(MAGIC_LAYOUT.scenes) do
        local x=q.x+(i-1)*q.step+q.w/2
        for _,y in ipairs({q.y+1,q.y+q.h/2,q.y+q.h-1}) do
            tap(d,x,y);assert(d.tapped==item.index,"Classic scene touch not aligned")
        end
        tap(d,x,q.y-1);assert(not d.tapped,"Touch above scene activated")
        tap(d,x,q.y+q.h+1);assert(not d.tapped,"Touch below scene activated")
        if i<4 then tap(d,x+q.w/2+3,q.y+q.h/2);assert(not d.tapped,"Scene gap activated") end
    end
    tap(d,650,280);assert(d.group=="on")
    tap(d,880,280);assert(d.group=="off")
    tap(d,405,585);assert(d.power==3)
    tap(d,m.nav.x+m.nav.step*1.5,m.nav.cy);assert(d.page==2)
    tap(d,m.heading.x+20,m.heading.y+20);assert(d.control=="group")
    tap(d,m.status.x+20,m.status.y+20);assert(d.control=="group")
    dirty={};d:_redrawMagicReadings({3},"ui",true)
    assert(#dirty==3 and dirty[2].mode=="ui")
    local r=dirty[2].region
    assert(r.x<=math.floor(q.x*w/1024) and r.y<=math.floor(q.y*h/758))
    assert(r.x+r.w>=math.ceil((q.x+3*q.step+q.w)*w/1024) and r.y+r.h>=math.ceil((q.y+q.h)*h/758))
    assert(r.x>0 and r.w<w and r.h<h/2,"Scene refresh must remain regional")
    d.preview.theme="editorial"
    for i,item in ipairs(MAGIC_LAYOUT.scenes) do
        local e=MAGIC_LAYOUT.scene;local x=e.x+(i-1)*e.step+e.w/2
        tap(d,x,e.y+1);assert(d.tapped==item.index)
        tap(d,x,e.y+e.h-1);assert(d.tapped==item.index)
        tap(d,x,e.y+e.h+2);assert(not d.tapped,"Editorial hit area changed")
    end
    d:_clearPainterCache();assert(active==0)
    print("OK "..w.."x"..h..": Classic cards aligned and visible, tap/refresh correct, unchanged other views and Editorial")
end
local preview=make(1024,758);preview.page=2;preview.preview.theme="classic"
preview.lights={{name="Cabeceira",status="Indisponível"},{name="Mesa",on=true,level=100},{name="Parede",on=true,level=100}}
preview.scene=0;preview.magic_status="2/3 OK · controle parcial"
dump(render(preview,false,true),"before")
dump(render(preview,false,false),"after")
dump(render(preview,true,false),"night")
''']
runner=next(shutil.which(x) for x in ("luajit","texlua","lua") if shutil.which(x))
with tempfile.TemporaryDirectory() as tmp:
    p=Path(tmp)/"editorial.lua";p.write_text("\n".join(parts))
    subprocess.run([runner,str(p)],check=True,timeout=30)

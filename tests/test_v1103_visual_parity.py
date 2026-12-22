"""All Editorial views: actual Lua painter, classic drawing equivalence, bounds and dark inversion."""
from pathlib import Path
import re, shutil, subprocess, tempfile, os
root=Path(__file__).resolve().parents[1]
src=(root/"ksd-main-v1103.lua").read_text()
old=(root/"ksd-main-v1102.lua").read_text()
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
function TextWidget:new(t)
    active=active+1;peak=math.max(peak,active)
    function t:getSize()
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
fn(src,"cachedPanelText"),fn(src,"panelPainter"),re.search(r"^local function unit.*$",src,re.M).group(),
fn(src,"iconFor"),re.search(r"^local function labelFor.*$",src,re.M).group(),fn(src,"weekday"),fn(src,"panelGray"),
fn(src,"_clearPainterCache",False),fn(src,"_weatherPresentationStale",False),fn(src,"_redrawMagicReadings",False),
fn(src,"_wolStatus",False),fn(src,"_wolVisible",False),
fn(src,"magicControlLayout"),fn(old,"_paintDisplay",False),fn(old,"_paintMagicControls",False),
fn(src,"paintTo",False),"local oldPaint,oldModal=DigitalClock._paintDisplay,DigitalClock._paintMagicControls",
fn(src,"_paintDisplay",False),fn(src,"_paintMagicControls",False),
r'''
local newPaint,newModal=DigitalClock._paintDisplay,DigitalClock._paintMagicControls
local epoch=os.time{year=2026,month=12,day=19,hour=12,min=45,sec=0}
local origdate=os.date
os.time=(function(old) return function(t) if t then return old(t) end;return epoch end end)(os.time)
os.date=function(fmt,t) return origdate(fmt,t or epoch) end
function DigitalClock:_weatherInterval()return 1800 end
function DigitalClock:_wifiConnected()return self.preview.wifi end
function DigitalClock:_wifiState()return self.preview.wifi end
function DigitalClock:_alertsStale()return false end
function DigitalClock:_alertStatus()return "Ativado" end
function DigitalClock:_getDateString() return "sábado, 19 de dezembro de 2026","calendar" end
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
    d.night_active=night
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
    return table.concat(bb.calls,"\n"):gsub("V1%.10%.[0123]","V1.10.X")
end
local function dump(bb,page)
    local path=os.getenv("KSD_EDITORIAL_DUMP")
    if not path then return end
    local f=assert(io.open(path.."/page"..page..".tsv","w"))
    f:write(table.concat(bb.calls,"\n"),"\n");f:close()
end
for _,wh in ipairs({{1024,758},{758,560},{768,576},{1280,960}}) do
    local d=make(wh[1],wh[2])
    for page=1,7 do
        cfg(d,page)
        d.preview.theme="classic"
        local a=render(d,false,true);local b=render(d,false,false)
        if page~=1 then assert(serialized(a)==serialized(b),"classic changed on page "..page) end
        d.preview.theme="editorial"
        a=render(d,false,false);b=render(d,true,false)
        local original=render(d,false,true)
        assert(serialized(a)==serialized(original),"Editorial changed on page "..page)
        assert(serialized(a)==serialized(b),"night paint differs on page "..page)
        for _,v in ipairs(labels[page]) do assert(contains(a,v),"missing label "..page..": "..v) end
        checkText(a,page)
        if wh[1]==1024 then dump(a,page) end
    end
    -- Offline/stale/no forecast must render on all pages and still fit.
    d.preview.wifi=false;d.forecast=nil;d.forecast_stamp=nil;d.hasAlert=true
    for page=1,7 do cfg(d,page);checkText(render(d,false,false),page) end
    d:_clearPainterCache();assert(active==0)
    print("OK "..wh[1].."x"..wh[2]..": 7 views, exact parity except classic clock, Editorial labels and bounds, day/night and no data")
end
local d=make(1024,758);d.preview.theme="editorial";d.page=5
local a=render(d,false,false);dirty={};d:_wolStatus("Inicializando");local b=render(d,false,false)
assert(#dirty==1 and dirty[1].region.x==255 and dirty[1].region.y==283)
local changed=0
for _,v in ipairs(b.texts) do if v.txt=="Inicializando" then
    local r=dirty[1].region
    assert(v.x>=r.x and v.y>=r.y and v.x+v.w<=r.x+r.w and v.y+v.h<=r.y+r.h);changed=changed+1
end end;assert(changed==1)
d.page=2;a=render(d,false,false);d.lights[2].on=true;d.lights[2].level=70;d.scene=3;d.magic_status="Consulta concluída";dirty={}
d:_redrawMagicReadings({2},"ui",true);b=render(d,false,false)
assert(#dirty==3)
for _,label in ipairs({"Ligada · ~70%","Consulta concluída","Ativa"}) do
  for _,v in ipairs(b.texts) do if v.txt==label then
    local found=false
    for _,entry in ipairs(dirty) do local r=entry.region
      if v.x>=r.x and v.y>=r.y and v.x+v.w<=r.x+r.w and v.y+v.h<=r.y+r.h then found=true end
    end
    assert(found,"dirty region missed "..label)
  end end
end
local menu=magicControlLayout({{{text="− 10%"},{text="+ 10%"}},{{text="Cadastrar / editar fita"}}})
d.magic_controls=menu;d.magic_wizard=menu;local modal=render(d,false,false)
assert(contains(modal,"Cadastrar / editar fita"))
d:_clearPainterCache();assert(active==0 and peak<=34)
print("OK regional WOL/light/scene refresh, secondary modal and bounded cache")
''']
runner=next(shutil.which(x) for x in ("luajit","texlua","lua") if shutil.which(x))
with tempfile.TemporaryDirectory() as tmp:
    p=Path(tmp)/"editorial.lua";p.write_text("\n".join(parts))
    subprocess.run([runner,str(p)],check=True,timeout=30)

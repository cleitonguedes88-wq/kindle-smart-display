"""Classic devices preview, submenu, navigation, and regression."""
from pathlib import Path
import re, shutil, subprocess, tempfile, os
root=Path(__file__).resolve().parents[1]
src=(root/"ksd-main.lua").read_text()
old=(root/"ksd-main-v11011.lua").read_text()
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
local InfoMessage={new=function(_,v)return v end}
function UIManager:show(v)assert(v.text)end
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
fn(src,"_paintDisplay",False),fn(src,"_paintMagicControls",False),fn(src,"onPanelTap",False),fn(src,"onPanelSwipe",False),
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
        if kind=="T" then self.texts[#self.texts+1]={x=x,y=y,w=w,h=h,txt=txt,sz=sz,bold=bold} end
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
        if call:find("V1%.10%.%d+") or call:find("\tV2%.0%.0\t") then
            -- The wider version label legitimately changes its measured box.
            normalized[#normalized+1]="VERSION"
        else normalized[#normalized+1]=call end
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
function DigitalClock:_cancelWolMonitor()self.wol_menu_open=nil end
function DigitalClock:_startWolMonitor()end
function DigitalClock:_sendWol()self.sent=(self.sent or 0)+1 end
function DigitalClock:_showWolDialog()self.edit_calls=(self.edit_calls or 0)+1 end
function DigitalClock:_verifyWol()self.verify_calls=(self.verify_calls or 0)+1 end
function DigitalClock:_cancelMagicScan()end
function DigitalClock:_cancelMagicRefresh()end
function DigitalClock:_showMagicSceneDialog(i)self.tapped=i end
function DigitalClock:_showMagicControls(i)self.control=i or "group" end
function DigitalClock:_toggleMagicPower(i)self.power=i end
function DigitalClock:_controlMagicGroup(action)self.group=action end
function DigitalClock:_refreshWeatherNow() self.manual_calls=(self.manual_calls or 0)+1 end

function DigitalClock:_cancelAutoLight()end
function DigitalClock:_syncAutoLight()self.auto_sync=true end
function DigitalClock:_setLightPercent(v)self.light=v;return true end
function DigitalClock:_networkManager()return {} end
function DigitalClock:_applyWifi(v)self.wifi_applied=v;return true end
function DigitalClock:_weatherDelay()return 1 end
function DigitalClock:_queueWeather()self.weather_queued=true end
function DigitalClock:_queueAlerts()self.alert_queued=true end
function DigitalClock:_cancelAlerts()self.alert_cancelled=true end
function DigitalClock:_savePreferences()self.saves=(self.saves or 0)+1;return true end
function DigitalClock:_showAuditMenu()self.audit_calls=(self.audit_calls or 0)+1 end
G_reader_settings={readSetting=function()return {} end,isTrue=function()return false end}
local ota_target
local item={name="ksd_ota_validacao",path="plugins/ksd_ota_validacao.koplugin"}
package.loaded.pluginloader={enabled_plugins={item},disabled_plugins={},loaded_plugins={ksd_ota_validacao=item}}
package.loaded.ksd_ota_service_v1={ksd_revision="KSD-OTA-S2A-V1",ksd_transition_revision=expected_transition and "KSD-OTA-S2B-V1" or nil,ksd_recovery_revision=expected_recovery and "KSD-OTA-S2C-V1" or nil,check=function()ota_target.ota_calls=(ota_target.ota_calls or 0)+1 end}
function DigitalClock:_maintenance1103(action)
    assert(action=="ota2" or (expected_transition and action=="ota3") or (expected_recovery and action=="ota4"))
    if action=="ota2" then self.ota_maintenance=(self.ota_maintenance or 0)+1
    elseif action=="ota3" then self.ota_maintenance2=(self.ota_maintenance2 or 0)+1
    else self.ota_maintenance3=(self.ota_maintenance3 or 0)+1 end
end
function DigitalClock:onTapClose()ota_target=self;self.panel_open=false;self.settings_menu=nil end
function UIManager:scheduleIn(_,cb)cb()end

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
    local d=make(wh[1],wh[2])
    for page=1,7 do
        cfg(d,page)
        for _,theme in ipairs({"classic","editorial"}) do
            d.preview.theme=theme
            local a=render(d,false,true);local b=render(d,false,false)
            if page~=6 or theme~="classic" then
                assert(page==7 or serialized(a)==serialized(b),"Unrelated view changed: "..theme.." / "..page)
            end
        end
    end
    cfg(d,6);d.preview.theme="classic";d.preview.eco=false;d.powerd.getCapacity=function()return 97 end
    for _,mode in ipairs({"main","system","climate"}) do
        d.settings_menu=mode~="main" and mode or nil
        local bb=render(d,false,false)
        checkText(bb,mode)
        if mode=="main" then
            for _,s in ipairs({"Configurações","Modo de exibição","Brilho automático","Temas","Sistema","Clima","Buscar atualizações"}) do assert(contains(bb,s),s) end
            for _,s in ipairs({"Economia de energia","Inicialização automática","Alertas do clima","Atualização do clima","Retorno ao relógio"}) do assert(not contains(bb,s),s) end
        elseif mode=="system" then
            for _,s in ipairs({"Sistema","Wi-Fi","Economia de energia","Retorno automático","Inicialização automática","Retorno ao relógio","Voltar"}) do assert(contains(bb,s),s) end
        else
            for _,s in ipairs({"Clima","Alertas do clima","Atualização do clima","Voltar"}) do assert(contains(bb,s),s) end
        end
        assert(serialized(bb)==serialized(render(d,true,false)),"Night painting mismatch")
        if wh[1]==1024 then dump(bb,mode) end
    end
    -- Actual tap handler, including page gating and unchanged preference side effects.
    local function click(b) tap(d,b.x+b.w/2,b.y+b.h/2) end
    local c=SETTINGS_LAYOUT.classic
    local function snapshot()
        local t={};for k,v in pairs(d.preview) do t[k]=v end;return t
    end
    local function unchanged(t)
        for k,v in pairs(d.preview) do assert(t[k]==v,"hidden action changed "..k) end
    end
    cfg(d,6);d.settings_menu=nil;d.preview.theme="classic";d.preview.brightness_auto=true
    local before=snapshot()
    click(c.plus);click(c.minus);click(c.slider);unchanged(before)
    click(c.toggles.brightness_auto);assert(not d.preview.brightness_auto and d.light==d.preview.brightness)
    local level=d.preview.brightness;click(c.plus);assert(d.preview.brightness==math.min(100,level+10))
    click(c.minus);assert(d.preview.brightness==level)
    tap(d,c.slider.x+c.slider.w*.75,c.slider.y+20);assert(d.preview.brightness==75)
    click(c.toggles.brightness_auto);assert(d.preview.brightness_auto and d.auto_sync and d.preview.brightness==75)
    for i,v in ipairs(c.mode.values) do
        tap(d,c.mode.x+(i-1)*c.mode.step+10,c.mode.y+10);assert(d.preview.night_mode==v)
    end
    before=snapshot();click(c.menus.system);assert(d.settings_menu=="system");unchanged(before)
    -- All system preferences remain operable.
    for _,k in ipairs({"wifi","eco","auto","startup"}) do
        local v=d.preview[k];click(c.toggles[k]);assert(d.preview[k]==not v,k)
        click(c.toggles[k]);assert(d.preview[k]==v,k)
    end
    local timeout=d.preview.timeout;click(c.timeout);assert(d.preview.timeout~=timeout)
    before=snapshot();tap(d,180,600);unchanged(before);assert(d.settings_menu=="system")
    click(c.back);assert(not d.settings_menu and d.settings_open)
    click(c.menus.climate);assert(d.settings_menu=="climate")
    local alerts=d.preview.alerts;click(c.toggles.alerts);assert(d.preview.alerts==not alerts)
    click(c.toggles.alerts);assert(d.preview.alerts==alerts)
    local interval=d.preview.interval;click(c.interval);assert(d.preview.interval~=interval);assert(d.weather_queued)
    before=snapshot();tap(d,180,500);unchanged(before)
    d:onPanelSwipe(nil,{direction="north"});assert(d.settings_open and not d.settings_menu)
    click(c.menus.themes);assert(d.theme_picker and not d.settings_menu)
    tap(d,512,672);assert(not d.theme_picker and d.settings_open and not d.settings_menu)
    click(c.menus.system);tap(d,510,727);assert(not d.settings_menu and not d.settings_open)
    d:onPanelSwipe(nil,{direction="south"});assert(d.settings_open and not d.settings_menu)
    click(c.menus.climate);d:onPanelSwipe(nil,{direction="west"});assert(d.settings_menu=="climate")
    d:onPanelSwipe(nil,{direction="north"});d:onPanelSwipe(nil,{direction="north"});assert(not d.settings_menu and not d.settings_open)
    -- Footer access and guarded OTA invocation are unchanged.
    cfg(d,6);click(c.menus.system);tap(d,950,731);assert(d.audit_calls==1)
    click(c.back);tap(d,730,702);assert(d.ota_calls==1 and not d.panel_open)
    -- Explicit false is a valid KOReader enabled flag; explicit true remains blocked.
    d.panel_open=true;cfg(d,6)
    G_reader_settings.readSetting=function()return {ksd_ota_validacao=false} end
    tap(d,730,702);assert(d.ota_calls==2 and not d.panel_open)
    d.panel_open=true;cfg(d,6)
    G_reader_settings.readSetting=function()return {ksd_ota_validacao=true} end
    tap(d,730,702);assert(d.ota_calls==2 and d.panel_open)
    G_reader_settings.readSetting=function()return {} end
    if expected_recovery then
        package.loaded.ksd_ota_service_v1.ksd_recovery_revision=nil
        tap(d,730,702);assert(d.ota_calls==2 and d.ota_maintenance3==1 and not d.panel_open)
        d.panel_open=true;cfg(d,6)
        package.loaded.ksd_ota_service_v1.ksd_recovery_revision="KSD-OTA-S2C-V1"
    end
    if expected_transition then
        package.loaded.ksd_ota_service_v1.ksd_transition_revision=nil
        tap(d,730,702);assert(d.ota_calls==2 and d.ota_maintenance2==1 and not d.panel_open)
        d.panel_open=true;cfg(d,6)
        package.loaded.ksd_ota_service_v1.ksd_transition_revision="KSD-OTA-S2B-V1"
    end
    package.loaded.ksd_ota_service_v1.ksd_revision=nil
    tap(d,730,702);assert(d.ota_calls==2 and d.ota_maintenance==1 and not d.panel_open)
    package.loaded.ksd_ota_service_v1.ksd_revision="KSD-OTA-S2A-V1"
    d.panel_open=true;cfg(d,6);d.preview.theme="editorial"
    click(SETTINGS_LAYOUT.theme);assert(d.theme_picker)
    tap(d,512,672);assert(not d.theme_picker)
    local b=d.preview.brightness_auto;tap(d,540,465);assert(d.preview.brightness_auto==not b)
    assert(d.saves and d.saves>0)
    print("OK: all settings actions, submenu gating, footer/manual OTA and Editorial")
    d:_clearPainterCache();assert(active==0)
    print("OK "..wh[1].."x"..wh[2]..": settings preview, text bounds, unchanged other screens")
end
''']
version=tuple(map(int,re.search(r"V(\d+\.\d+\.\d+)",src.splitlines()[0]).group(1).split(".")))
parts.insert(0,"local expected_transition="+("true" if version>=(1,10,20) else "false")+";local expected_recovery="+("true" if version>=(1,10,21) else "false"))
runner=next(shutil.which(x) for x in ("luajit","texlua","lua") if shutil.which(x))
with tempfile.TemporaryDirectory() as tmp:
    p=Path(tmp)/"editorial.lua";p.write_text("\n".join(parts))
    subprocess.run([runner,str(p)],check=True,timeout=30)

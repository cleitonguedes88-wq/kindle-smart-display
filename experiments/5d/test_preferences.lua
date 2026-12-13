
local function make(saved)
    local o=setmetatable({},{__index=DigitalClock})
    context={saved=saved,flushes=0,store={}}
    function context.store:readSetting(k)
        assert(k=="preferences")
        if context.readError then error("read error")end
        return context.saved
    end
    function context.store:saveSetting(k,v)
        assert(k=="preferences")
        if context.saveError then error("save error")end
        if context.saveFalse then return false end
        context.written=v
    end
    function context.store:flush()
        context.flushes=context.flushes+1
        if context.flushError then error("flush error")end
        if context.flushFalse then return false end
    end
    return o,context
end
local o,c=make(nil);o:_loadPanelPreferences()
assert(o.preview.wifi==true and o.preview.brightness==30 and o.preview.timeout==60 and o.preview.interval==30 and o.preview.night_mode=="auto")
o,c=make({wifi=false,eco=false,auto=false,startup=false,alerts=false,night=false,brightness=77,timeout=300,interval=15})
o:_loadPanelPreferences();assert(not o.preview.wifi and not o.preview.eco and not o.preview.auto and not o.preview.startup and not o.preview.alerts)
assert(o.preview.night_mode=="day" and not o.preview.night and o.preview.brightness==75 and o.preview.timeout==300 and o.preview.interval==15)
o,c=make({wifi="false",brightness=-1,timeout=31,interval=2,night_mode="bad"})
o:_loadPanelPreferences();assert(o.preview.wifi and o.preview.brightness==30 and o.preview.timeout==60 and o.preview.interval==30 and o.preview.night_mode=="auto")
o,c=make({night_mode="night",night=true,brightness=100});o:_loadPanelPreferences()
assert(o.preview.night_mode=="night" and not o.preview.night and o.preview.brightness==100)
o,c=make({});c.openError=true;o:_loadPanelPreferences();assert(not o.persistence and o.preview.brightness==30)
o,c=make({});c.readError=true;o:_loadPanelPreferences();assert(not o.persistence and o.preview.brightness==30)
o,c=make({});o:_loadPanelPreferences();assert(o:_savePreferences() and c.flushes==1)
o.preview.brightness=65;assert(c.written.brightness==30)
for _,fault in ipairs({"saveError","saveFalse","flushError","flushFalse"}) do
    o,c=make({});o:_loadPanelPreferences();c[fault]=true
    o.preview.brightness=55
    assert(not o:_savePreferences() and c.notice and o.preview.brightness==55)
end
o,c=make({});o:_loadPanelPreferences();o.persistence=nil
assert(not o:_savePreferences() and c.notice)
print("OK preferences: 12 cases, legacy values, corrupt settings, unavailable store, snapshot and save errors")

o,c=make({});o:_loadPanelPreferences()
assert(o:_preferencesStatus()=="Preferências salvas automaticamente")
c.flushFalse=true;o.preview.brightness=55
assert(not o:_savePreferences() and o:_preferencesStatus()=="Não salvo · Toque para tentar")
c.flushFalse=false
assert(o:_savePreferences() and not o.preferences_unsaved and c.written.brightness==55)
assert(o:_preferencesStatus()=="Preferências salvas automaticamente")
o,c=make({});c.readError=true;o:_loadPanelPreferences()
assert(o:_preferencesStatus()=="Configurações indisponíveis")
print("OK preferences status: 4 cases, failure, retry, unavailable storage")

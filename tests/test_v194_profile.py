"""V1.9.4: exercise the actual planner and settings changes without touching a device."""
from pathlib import Path
import shutil, subprocess, tempfile, re
SRC=(Path(__file__).resolve().parents[1]/"ksd-main.lua").read_text()
block=SRC[SRC.index('local KSD_LIGHT_PLUGINS='):SRC.index('function DigitalClock:_changeLightProfile(')]
assert 'os.execute' not in block and 'io.open' not in block
assert 'plugins_disable_external' in block and 'trustedInstance("ksd_ota_validacao")' in block
assert SRC.count('self:_stageLightProfile(current)')==1 # only explicit confirmation, no startup mutation
assert 'inside(870,704,121,50)' in SRC
script=r'''
local DigitalClock={}
local data={}
local fail_key
local G_reader_settings={}
function G_reader_settings:readSetting(k) return data[k] end
function G_reader_settings:isTrue(k) return data[k]==true end
function G_reader_settings:saveSetting(k,v) if fail_key==k then fail_key=nil;error('injected') end;data[k]=v end
function G_reader_settings:delSetting(k) data[k]=nil end
'''+block+r'''
local p=setmetatable({},{__index=DigitalClock})
local installed={}
for name in pairs(KSD_LIGHT_PLUGINS) do installed[name]=true end
assert(installed.calibre==nil and installed.SSH==nil and installed.httpinspector==nil and installed.digitalclock==nil and installed.autodim==nil and installed.ksd_ota_validacao==nil)
local old={opds=true,bookshortcuts=false,SSH=false,other=true}
local plan=assert(lightProfilePlan(old,nil,installed,false))
assert(#plan.changes==9 and plan.disabled.bookshortcuts and plan.disabled.opds and plan.disabled.SSH==false and plan.disabled.other)
assert(old.wallabag==nil and old.bookshortcuts==false and old.opds==true) -- no in-place mutation
assert(plan.journal.prior.opds==nil and plan.journal.prior.bookshortcuts=='false' and plan.journal.prior.wallabag=='absent')
assert(not lightProfilePlan(plan.disabled,plan.journal,installed,false))
-- Manual re-enable and unrelated changes are preserved; already-disabled plugins remain disabled.
plan.disabled.wallabag=false;plan.disabled.new_plugin=true
local restored=assert(lightProfilePlan(plan.disabled,plan.journal,installed,true))
assert(restored.disabled.bookshortcuts==false and restored.disabled.wallabag==false and restored.disabled.opds==true and restored.disabled.new_plugin==true and restored.journal==nil and restored.disabled.qrclipboard==nil)
assert(not lightProfilePlan('invalid',nil,installed,false))
assert(not lightProfilePlan({}, {version=1,prior={SSH='absent'}},installed,true))
assert(not lightProfilePlan({}, {version=1,prior={opds=true}},installed,true))
assert(not lightProfilePlan({},nil,{},false))
assert(not lightProfilePlan({},nil,installed,true))
-- Validate actual KOReader loader names and paths; duplicates and unknown paths never become eligible.
local function inst(n,path)return {name=n,path=path or 'plugins/'..n..'.koplugin'} end
local dc,ota=inst('digitalclock'),inst('ksd_ota_validacao')
local loader={enabled_plugins={dc,ota,inst('readtimer'),inst('opds'),inst('opds'),inst('newsdownloader','/other/plugins/newsdownloader.koplugin'),inst('wallabag')},disabled_plugins={inst('wallabag')},loaded_plugins={digitalclock=dc,ksd_ota_validacao=ota}}
package.loaded.pluginloader=loader
package.loaded.ksd_ota_service_v1={check=function()end}
local fresh=assert(p:_lightProfilePlan(false))
assert(#fresh.changes==1 and fresh.changes[1]=='readtimer')
loader.loaded_plugins.ksd_ota_validacao=nil;assert(not p:_lightProfilePlan(false));loader.loaded_plugins.ksd_ota_validacao=ota
package.loaded.ksd_ota_service_v1={};assert(not p:_lightProfilePlan(false));package.loaded.ksd_ota_service_v1={check=function()end}
data.plugins_disabled={ksd_ota_validacao=true};assert(not p:_lightProfilePlan(false));data.plugins_disabled=nil
data.plugins_disable_external=true;assert(not p:_lightProfilePlan(false));data.plugins_disable_external=nil
-- Explicit stage either saves both records in memory or rolls back both on injected save failure.
fail_key=KSD_PROFILE_KEY;assert(not p:_stageLightProfile(fresh));assert(data.plugins_disabled==nil and data[KSD_PROFILE_KEY]==nil)
assert(p:_stageLightProfile(fresh));assert(data.plugins_disabled.readtimer and data[KSD_PROFILE_KEY].prior.readtimer=='absent')
local undo=assert(p:_lightProfilePlan(true));assert(p:_stageLightProfile(undo));assert(data.plugins_disabled.readtimer==nil and data[KSD_PROFILE_KEY]==nil)
print('OK: allowlist, original settings, duplicate paths, missing recovery service, rollback and restore')
'''
runner=next(shutil.which(x) for x in ('luajit','texlua','lua') if shutil.which(x))
with tempfile.TemporaryDirectory() as tmp:
    test=Path(tmp)/'test.lua';test.write_text(script)
    subprocess.run([runner,str(test)],check=True,timeout=15)
# Runtime diagnostic must not use external commands or reveal keys/addresses.
run=SRC[SRC.index('local function localAuditRuntime('):SRC.index('function DigitalClock:_showLocalAudit()')]
assert 'os.execute' not in run and 'io.popen' not in run and 'authorized_keys' not in run
runtime=r'''
local KSD_LIGHT_PLUGINS={readtimer=true,wallabag=true}
local KSD_PROFILE_KEY="ksd_light_profile_v1"
local values={autodim_starttime_minutes=5,autowarmth_activate=0,SSH_autostart=true,SSH_allow_no_password=false,SSH_key_only_auth=true,httpinspector={autostart=false},plugins_disabled={wallabag=true}}
local settings={readSetting=function(_,key)return values[key]end}
local loader={loaded_plugins={httpinspector={http_socket={}},readtimer={}}}
local files={['/tmp/dropbear_koreader.pid']='123\n',['/proc/123/comm']='dropbear\n',['/proc/self/status']='Name: koreader\nVmRSS: 86400 kB\n',['/proc/mounts']='/dev/mmcblk0 /mnt/us vfat rw 0 0\n'}
local io={open=function(path) local data=files[path];if not data then return nil end;return {read=function(_,n)return data:sub(1,n)end,close=function()end}end}
'''+run+r'''
local lines={};localAuditRuntime(lines,settings,loader)
local msg=table.concat(lines,'\n')
assert(msg:find('AutoDim configurado: Sim',1,true))
assert(msg:find('AutoWarmth configurado: Não',1,true))
assert(msg:find('SSH somente chave: Sim',1,true))
assert(msg:find('SSH processo pelo PID do KOReader: Identificado',1,true))
assert(msg:find('HTTPInspector socket: Presente',1,true))
assert(msg:find('86400 kB',1,true) and msg:find('vfat',1,true))
files['/tmp/dropbear_koreader.pid']='../../invalid';lines={};localAuditRuntime(lines,settings,{})
msg=table.concat(lines,'\n');assert(msg:find('SSH processo pelo PID do KOReader: Não confirmado',1,true) and msg:find('HTTPInspector socket: Não confirmado',1,true))
print('OK: local runtime metrics, missing status, malformed PID ignored')
'''
with tempfile.TemporaryDirectory() as tmp:
    test=Path(tmp)/'runtime.lua';test.write_text(runtime)
    subprocess.run([runner,str(test)],check=True,timeout=15)

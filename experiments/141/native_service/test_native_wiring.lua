-- Test literal source fragments without loading service, FFI or KOReader.
local path=assert(arg[1]);local f=assert(io.open(path,'rb'));local source=f:read('*a');f:close()
assert(loadfile(path))
local begin=assert(source:find('local ROOT="/mnt/us/koreader"',1,true));local finish=assert(source:find('local function validhash(s)',begin,true));local block=source:sub(begin,finish-1)
local function fixture()
 local d={held=false,acquire=0,release=0,writes=0,residue=false,deny=false,settings='./settings'}
 local env=setmetatable({
  DataStorage={getSettingsDir=function()return d.settings end,getFullDataDir=function()return '/mnt/us/koreader' end},
  TARGET_DIR='/mnt/us/koreader/plugins/digitalclock.koplugin',
  mode=function()return 'directory'end,
  lfs={currentdir=function()return '/mnt/us/koreader'end,symlinkattributes=function()if d.residue then return {} end;return nil,'missing',2 end},
  NativeLock={new=function(path)assert(path=='/mnt/us/koreader/settings/ksd-ota-release-v1/transition-141.lock');return {
    held=function()return d.held end,
    withLock=function(fn)assert(not d.held and not d.deny);d.held=true;d.acquire=d.acquire+1;local ok,r=pcall(fn);d.held=false;d.release=d.release+1;if not ok then error(r,0)end;return r end,
  }end},
  NativePut={put=function(path,bytes,lfs,held)assert(d.held and held());d.writes=d.writes+1;if d.fail then error('write failure')end;return true end},
 },{__index=_G})
 local chunk
 if _VERSION=="Lua 5.1" then
    chunk=assert(loadstring(block..'\nreturn {directory=directory,withOperation=withOperation,put=put}','wiring'));setfenv(chunk,env)
 else
    chunk=assert(load(block..'\nreturn {directory=directory,withOperation=withOperation,put=put}','wiring','t',env))
 end
 return chunk(),d
end
local a,d=fixture();assert(not pcall(a.put,'x','data') and d.writes==0)
assert(a.withOperation(function()return a.put('x','data')end));assert(d.writes==1 and d.acquire==1 and d.release==1 and not d.held)
d.deny=true;assert(not pcall(a.withOperation,function()a.put('x','data')end));assert(d.writes==1);d.deny=false
d.residue=true;assert(not pcall(a.withOperation,function()a.put('x','data')end));assert(d.writes==1 and not d.held);d.residue=false
d.fail=true;assert(not pcall(a.withOperation,function()a.put('x','data')end));assert(d.writes==2 and not d.held);d.fail=false
assert(a.withOperation(function()assert(not pcall(a.withOperation,function()end));return a.put('x','data')end));assert(d.writes==3)
d.settings='/unexpected';assert(not pcall(a.withOperation,function()a.put('x','data')end));assert(d.writes==3)
assert(source:find('pcall(withOperation,prepare)',1,true) and source:find('pcall(withOperation,fn)',1,true) and source:find('pcall(withOperation,function()ready(directory())end)',1,true))
assert(not source:find('os.execute("sync")',1,true))
assert(source:find('reset(t,"confirm"); info("Servico migrado: ativacao inicial bloqueada.',1,true))
print('OK: literal native service wiring: lock, no naked writes, failure cleanup, nested operation, residue and path rejection; syntax approved')

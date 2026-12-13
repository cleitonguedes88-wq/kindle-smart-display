local f=assert(io.open('experiments/141/probe/probe_body.lua','r'))
local body=f:read('*a');f:close()
local run=assert(loadstring(body..'\nreturn run'))()
local ACTIVE="6f95bb47ba2873f3b3d2cda3e0027b3933c1c5de991c2669aa8dfe98d5d6c625"
local BACKUP="d414a81f6dd5a5b46f44c64c4c41a6a1ff6095ff4facb8270354d9cad4a71eb2"
local map={['activated.txt']='KSD-OTA-ACTIVATED-V1\n',['state.txt']='KSD-STATE-V1\nhighest=13\nactive='..ACTIVE..'\nbackup='..BACKUP..'\npending=-\n',['boot_id']='aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa\n',['main.lua']='display',['backup-main.txt']='backup',['baseline.txt']='base',['service.lua']='service',['manifest.txt']='manifest',['manifest.sig']=string.rep('s',384)}
local hashes={abc='ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',display=ACTIVE,backup=BACKUP,base='ec054a70f26dac9fb1e6ef7e86607c5de4f612f85dc69cd0ebf6701f80cb5287',service='4eab746cf8040714864674cca6f6fd0748340e77d3a6c3971c83e8628132a993',manifest='2a0411e8e468acad4db969943a659e55bca610fa941bb0c0ed3d2ac9908be6e9'}
local p={arch=function()return 'arm'end,os=function()return 'Linux'end,cwd=function()return '/mnt/us/koreader'end,mode=function(path)return map[path:match('[^/]+$')] and 'file' or 'directory'end,read=function(path,n)return map[path:match('[^/]+$')]end,exe=function()return {dev=1,ino=2}end,flockSymbol=function()return true end,hash=function(s)return hashes[s]end,verify=function()return 1 end}
local function count()local n=0;for _,v in ipairs(run(p))do if v.ok then n=n+1 end end;return n end
assert(count()==12)
for _,k in ipairs({'boot_id','state.txt','main.lua','backup-main.txt','baseline.txt','service.lua','manifest.txt','manifest.sig'})do local orig=map[k];map[k]='corrupt';assert(count()<12,k);map[k]=orig end
local old=p.flockSymbol;p.flockSymbol=function()error('missing')end;assert(count()==11);p.flockSymbol=old
assert(loadfile('experiments/141/probe/probe_wrapper.lua'))
print('OK: compatibility probe model: 12 positive checks, 9 negative cases, wrapper syntax')

-- Experimental KOReader path resolver, read-only; no require/dofile of service.
-- Production entry point must use fixed Kindle root and actual DataStorage/lfs.
local M={}
local ROOT="/mnt/us/koreader"
local function directory(lfs,path)
    local current=""
    for component in path:gmatch("[^/]+") do
        assert(component~="." and component~="..","noncanonical component")
        current=current.."/"..component
        assert(lfs.symlinkattributes(current,"mode")=="directory","unsafe directory")
    end
end
function M.resolve(storage,lfs,root)
    root=root or ROOT
    assert(type(root)=="string" and root:sub(1,1)=="/" and root:sub(-1)~="/" and not root:find("//",1,true) and not root:find("%c"),"invalid root")
    directory(lfs,root)
    local raw=storage:getSettingsDir()
    -- v2026.07.1 returns './settings' for default data_dir='.'.
    -- Only accept the known directory of this installed plugin. No arbitrary
    -- KO_HOME, ambiguous relative paths, symlinks, or creation of directories.
    if raw=="./settings" then
        assert(lfs.currentdir()==root,"unexpected working directory")
        raw=root.."/settings"
    end
    assert(raw==root.."/settings","unexpected settings directory")
    assert(storage:getFullDataDir()==root,"unexpected data directory")
    local state=raw.."/ksd-ota-release-v1"
    for _,path in ipairs({root.."/plugins/digitalclock.koplugin",
        root.."/plugins/ksd_ota_validacao.koplugin",state}) do directory(lfs,path) end
    return root,state
end
function M.kindle(storage,lfs)
    return M.resolve(storage,lfs,ROOT)
end
return M

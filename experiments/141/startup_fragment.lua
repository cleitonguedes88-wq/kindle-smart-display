-- Read-only evidence for the transition review; never loads another service.
function Service.inspectStartup()
    assert(phase=="idle","OTA session not idle")
    local d=directory()
    local st=ready(d)
    assert(validhash(st.backup) and findBackup(d,st.backup),"backup not verified")
    assert(hash(baselineBytes())==BASE_HASH,"baseline invalid")
    return {component="KSD-OTA-141-SESSION-V1",highest=st.highest,
        active=st.active,backup=st.backup,pending=st.pending,
        service=hash(read("/mnt/us/koreader/plugins/ksd_ota_validacao.koplugin/service.lua",MAX))}
end

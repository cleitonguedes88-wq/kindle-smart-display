-- Preview interface: explicitly requested preparation only. No service
-- replacement, settings changes, restart, reactivation or OTA query.
local function ksd141PreviewAction(UIManager,InfoMessage,settings)
    local function notice(text) UIManager:show(InfoMessage:new{text=text}) end
    local ok,adapter,bytes=pcall(function()
        local A,b,crypto=ksd141EmbeddedCore()
        local storage=require("datastorage")
        local lfs=require("libs/libkoreader-lfs")
        local context={
            clock=os.time,
            disabledSettings=function()
                if settings:isTrue("plugins_disable_external") then return nil end
                return settings:readSetting("plugins_disabled",{})
            end,
            loaderState=function()return package.loaded["pluginloader"]end,
            cachedService=function()return package.loaded.ksd_ota_service_v1 end,
            -- No production exclusivity claim in this preview.
            singleInstance=function()return false end,
        }
        return A.kindle(storage,lfs,crypto,context),b
    end)
    if not ok then notice("Migracao indisponivel. Nenhum arquivo substituido.");return end
    local function progress()
        local good,result=pcall(adapter.progress,bytes)
        if not good or type(result)~="table" or result.writeAuthorized~=false then return nil end
        return result.stage
    end
    local stage=progress()
    local messages={
        disable_legacy="Desative o plugin KSD OTA no gerenciador de plugins e reinicie o KOReader. Nao busque atualizacoes pelo menu antigo.",
        reboot_required="Preparacao registrada. Reinicie completamente o Kindle, nao apenas o KOReader.",
        migration_blocked="Preparacao e reinicio verificados. Substituicao bloqueada: exclusividade do legado ainda nao autorizada.",
        expired="Manifesto expirado. Nenhuma instalacao permitida.",
        interrupted_write="Operacao anterior interrompida. Arquivos temporarios preservados. Nao apague nem tente instalar; solicite revisao.",
        completion_review="Novo servico encontrado. Reativacao depende de auditoria; nao inicie consultas.",
    }
    if stage~="prepare_required" then
        notice(messages[stage] or "Estado de migracao inconclusivo. Nenhum arquivo substituido.")
        return
    end
    local ConfirmBox=require("ui/widget/confirmbox")
    local used=false
    UIManager:show(ConfirmBox:new{
        text="Preparar migracao experimental? Sera criado somente o registro de intencao e o arquivo de bloqueio. Nenhum servico sera substituido.",
        ok_text="Preparar",cancel_text="Cancelar",dismissable=false,flush_events_on_show=true,
        cancel_callback=function()used=true end,
        ok_callback=function()
            if used then return end
            used=true
            if progress()~="prepare_required" then notice("Condicoes alteradas. Preparacao bloqueada.");return end
            local success,result=pcall(adapter.prepare,bytes,true)
            if success and (result=="reboot_required" or result=="prepared") then
                notice(messages.reboot_required)
            else notice("Preparacao inconclusiva. Nao repita nem remova arquivos sem revisar.") end
        end})
end

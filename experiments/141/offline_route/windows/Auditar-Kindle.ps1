param([string]$Drive = 'E:')
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Get-KsdEntry([string]$Path, [bool]$Optional = $false) {
    try { $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop }
    catch [System.Management.Automation.ItemNotFoundException] {
        if ($Optional) { return $null }
        throw "Arquivo ou pasta ausente: $Path"
    }
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Link ou reparse point: $Path" }
    return $item
}
function Get-KsdHash([string]$Path, [long]$Limit = 1048576) {
    $before = Get-KsdEntry $Path
    if ($before.PSIsContainer -or $before.Length -gt $Limit) { throw "Arquivo invalido: $Path" }
    $hash = (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
    $after = Get-KsdEntry $Path
    if ($after.PSIsContainer -or $after.Length -ne $before.Length -or $after.LastWriteTimeUtc -ne $before.LastWriteTimeUtc) { throw "Arquivo alterado durante leitura: $Path" }
    return $hash
}
function Assert-KsdHash([string]$Path,[string]$Expected,[long]$Limit = 1048576) {
    if ((Get-KsdHash $Path $Limit) -cne $Expected) { throw "SHA256 diferente: $Path" }
}
function Assert-KsdAbsent([string]$Path) {
    if ($null -ne (Get-KsdEntry $Path $true)) { throw "Arquivo inesperado ou operacao interrompida: $Path" }
}
function Get-KsdTextHash([string]$Text) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::ASCII.GetBytes($Text)))).Replace('-','').ToLowerInvariant() }
    finally { $sha.Dispose() }
}
function Invoke-KsdAudit([string]$Root) {
    $display = '6f95bb47ba2873f3b3d2cda3e0027b3933c1c5de991c2669aa8dfe98d5d6c625'
    $backup = 'd414a81f6dd5a5b46f44c64c4c41a6a1ff6095ff4facb8270354d9cad4a71eb2'
    $old = '4eab746cf8040714864674cca6f6fd0748340e77d3a6c3971c83e8628132a993'
    $new = '3d68e7ea58e236abf781b439bedc8d72e67fd280a79aa4f98c4244c03a5846c3'
    $settings = Join-Path $Root 'settings'
    $state = Join-Path $settings 'ksd-ota-release-v1'
    $plugins = Join-Path $Root 'plugins'
    $svc = Join-Path $plugins 'ksd_ota_validacao.koplugin'
    $dd = Join-Path $plugins 'digitalclock.koplugin'
    foreach ($dir in @([IO.Path]::GetPathRoot($Root),$Root,$settings,$state,$plugins,$svc,$dd)) {
        if (-not (Get-KsdEntry $dir).PSIsContainer) { throw "Pasta invalida: $dir" }
    }
    $pins = @{
        (Join-Path $dd 'main.lua') = $display
        (Join-Path $state 'backup-main.txt') = $backup
        (Join-Path $svc 'baseline.txt') = 'ec054a70f26dac9fb1e6ef7e86607c5de4f612f85dc69cd0ebf6701f80cb5287'
        (Join-Path $svc 'main.lua') = '4ce12346fbf25c7461c7d34860354ab48f7a52493a0372a043a5eaae6c188cfb'
        (Join-Path $svc '_meta.lua') = '714fbcae9f37b09a182df25b5eef682b46345ed36148823bd4f6c5c691f53cd1'
        (Join-Path $state 'manifest.txt') = '2a0411e8e468acad4db969943a659e55bca610fa941bb0c0ed3d2ac9908be6e9'
        (Join-Path $state 'manifest.sig') = '325adbdceb2a7c5ecac16b540b311c36bc72315a715f1843f12238e479dd1eca'
        (Join-Path $state 'state.txt') = (Get-KsdTextHash "KSD-STATE-V1`nhighest=13`nactive=$display`nbackup=$backup`npending=-`n")
        (Join-Path $state 'activated.txt') = (Get-KsdTextHash "KSD-OTA-ACTIVATED-V1`n")
    }
    foreach ($p in $pins.Keys) { Assert-KsdHash $p $pins[$p] }
    $target = Join-Path $svc 'service.lua'
    $previous = Join-Path $state 'service-before-141.lua'
    $lock = Join-Path $state 'transition-141.lock'
    $payload = Join-Path $state 'payload.txt'
    $alternate = Join-Path $state 'backup-main-alt.txt'
    $intent = Join-Path $state 'transition-141.intent'
    Assert-KsdAbsent $alternate
    Assert-KsdAbsent $intent
    foreach ($p in @($pins.Keys) + @($target,$previous,$lock,$payload,$alternate,$intent)) {
        foreach ($suffix in @('.ksd-tmp','.ksd-141-tmp')) { Assert-KsdAbsent ($p+$suffix) }
    }
    if ($null -ne (Get-KsdEntry $payload $true)) { Assert-KsdHash $payload $display }
    $saved = $null -ne (Get-KsdEntry $previous $true)
    $locked = $null -ne (Get-KsdEntry $lock $true)
    if ($saved) { Assert-KsdHash $previous $old }
    if ($locked) { Assert-KsdHash $lock (Get-KsdTextHash '') 0 }
    $current = Get-KsdHash $target
    if ($current -ceq $new) {
        if (-not ($saved -and $locked)) { throw 'Servico novo sem backup e lock verificados.' }
        $status = 'NOVO_SERVICO_PRESENTE'
    } elseif ($current -ceq $old) {
        $status = 'SERVICO_ANTIGO_PRESENTE'
    } else { throw 'Servico OTA desconhecido.' }
    # Repeat critical reads; no authorization is inferred from this snapshot.
    foreach ($p in $pins.Keys) { Assert-KsdHash $p $pins[$p] }
    Assert-KsdHash $target $current
    Write-Output "Estado: $status"
    Write-Output 'Sequencia: 13; display, manifesto, assinatura e backup correspondem aos hashes esperados.'
    Write-Output "Backup do servico anterior: $saved; lock: $locked"
    Write-Output 'RESULTADO: AUDITORIA SOMENTE LEITURA APROVADA'
    Write-Output 'Nao prova que KOReader esta encerrado. Nao autoriza instalacao.'
}

if ($MyInvocation.InvocationName -ne '.') {
    try {
        if ($Drive -notmatch '^[A-Za-z]:$') { throw 'Informe somente a letra da unidade, por exemplo E:' }
        Invoke-KsdAudit (Join-Path ($Drive+'\') 'koreader')
    } catch {
        Write-Output ('RESULTADO: BLOQUEADO - '+$_.Exception.Message)
        exit 1
    }
}

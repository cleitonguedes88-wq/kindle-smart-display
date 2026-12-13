param(
    [string]$Drive = 'E:',
    [string]$Backup,
    [switch]$ConfirmarManutencao
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Write-KsdNew([string]$Path,[byte[]]$Bytes,[string]$Expected) {
    $f = [IO.File]::Open($Path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
    try {
        $f.Write($Bytes,0,$Bytes.Length)
        $f.Flush($true)
    } finally { $f.Dispose() }
    Assert-KsdHash $Path $Expected
}
function Move-KsdReplacement([string]$Stage,[string]$Target) {
    if ([IO.Path]::GetDirectoryName($Stage) -ne [IO.Path]::GetDirectoryName($Target)) {
        throw 'Substituicao exige o mesmo diretorio.'
    }
    if (-not ('KsdNativeMove' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class KsdNativeMove {
    [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true, ExactSpelling=true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static extern bool MoveFileExW(string source, string destination, uint flags);
}
'@
    }
    if (-not [KsdNativeMove]::MoveFileExW($Stage,$Target,9)) {
        $err = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
        throw "Substituicao nao confirmada (Win32 $err). Preserve todos os arquivos."
    }
}
function Invoke-KsdMaintenance([string]$Letter,[string]$BackupPath) {
    if ($Letter -notmatch '^[A-Za-z]:$' -or [string]::IsNullOrWhiteSpace($BackupPath)) {
        throw 'Informe a unidade e o backup ja aprovado.'
    }
    $root = Join-Path ($Letter+'\') 'koreader'
    $backupRoot = [IO.Path]::GetFullPath($BackupPath)
    if ([IO.Path]::GetPathRoot($backupRoot).TrimEnd('\') -ieq $Letter) { throw 'Backup deve estar no computador, fora do Kindle.' }
    if ([IO.Path]::GetFileName($backupRoot) -notmatch '^KSD-Backup-\d{8}-\d{6}$') { throw 'Pasta de backup inesperada.' }
    $old = '4eab746cf8040714864674cca6f6fd0748340e77d3a6c3971c83e8628132a993'
    $new = '3d68e7ea58e236abf781b439bedc8d72e67fd280a79aa4f98c4244c03a5846c3'
    $candidate = Join-Path $PSScriptRoot 'ksd-service-141.lua'
    Assert-KsdHash $candidate $new 28252
    $bytes = [IO.File]::ReadAllBytes($candidate)
    if ($bytes.Length -ne 28252) { throw 'Tamanho do candidato incorreto.' }
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        if (([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-','').ToLowerInvariant() -cne $new) { throw 'Candidato alterado.' }
    } finally { $sha.Dispose() }
    Write-Host 'Verificando backup no computador e Kindle...'
    Invoke-KsdAudit $backupRoot
    Invoke-KsdAudit $root
    $rel = 'plugins\ksd_ota_validacao.koplugin\service.lua'
    $target = Join-Path $root $rel
    $saved = Join-Path $backupRoot $rel
    $state = Join-Path $root 'settings\ksd-ota-release-v1'
    $previous = Join-Path $state 'service-before-141.lua'
    $lock = Join-Path $state 'transition-141.lock'
    $stage = $target+'.ksd-141-tmp'
    Assert-KsdHash $target $old
    Assert-KsdHash $saved $old
    foreach ($p in @($previous,$lock,$stage)) { Assert-KsdAbsent $p }
    Write-KsdNew $previous ([IO.File]::ReadAllBytes($saved)) $old
    Write-KsdNew $lock ([byte[]]@()) (Get-KsdTextHash '')
    Invoke-KsdAudit $root
    Write-KsdNew $stage $bytes $new
    Assert-KsdHash $previous $old
    Assert-KsdHash $saved $old
    Assert-KsdHash $lock (Get-KsdTextHash '') 0
    Assert-KsdHash $target $old
    Assert-KsdHash $stage $new
    Move-KsdReplacement $stage $target
    Assert-KsdAbsent $stage
    Assert-KsdHash $target $new
    Invoke-KsdAudit $root
    Write-Host 'RESULTADO: MANUTENCAO CONCLUIDA; V1.4.0 E SEQUENCIA 13 PRESERVADAS.'
    Write-Host 'Ejete com seguranca. Nao inicie atualizacao antes da revisao.'
}

if ($MyInvocation.InvocationName -ne '.') {
    try {
        if (-not $ConfirmarManutencao) { throw 'Confirmacao explicita necessaria.' }
        $auditor = Join-Path $PSScriptRoot 'Auditar-Kindle.ps1'
        if ((Get-FileHash -LiteralPath $auditor -Algorithm SHA256).Hash.ToLowerInvariant() -cne '7357c2923f828d779616e3cb90807993937dbc134b2e5d32970bf58272c65949') { throw 'Auditor diferente da versao validada.' }
        . $auditor -Drive $Drive
        Invoke-KsdMaintenance $Drive $Backup
    } catch {
        Write-Host ('RESULTADO: BLOQUEADO OU INCONCLUSIVO - '+$_.Exception.Message)
        Write-Host 'Nao repita, nao apague arquivos e nao abra KOReader. Envie o resultado.'
        exit 1
    }
}

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/Auditar-Kindle.ps1"
. "$PSScriptRoot/Manutencao-Kindle.ps1"
function Assert-True($ok) { if (-not $ok) { throw 'test failed' } }
function Reject([scriptblock]$code) {
    $failed=$false
    try { & $code | Out-Null } catch { $failed=$true }
    Assert-True $failed
}
$root=Join-Path ([IO.Path]::GetTempPath()) ('ksd-maintenance-'+[Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root | Out-Null
try {
    $target=Join-Path $root 'service.lua'
    $stage=$target+'.ksd-141-tmp'
    $previous=Join-Path $root 'previous'
    $lock=Join-Path $root 'lock'
    $old=[Text.Encoding]::ASCII.GetBytes('old')
    $new=[Text.Encoding]::ASCII.GetBytes('new')
    Write-KsdNew $target $old (Get-KsdTextHash 'old')
    Write-KsdNew $previous $old (Get-KsdTextHash 'old')
    Write-KsdNew $lock ([byte[]]@()) (Get-KsdTextHash '')
    Reject { Write-KsdNew $previous $new (Get-KsdTextHash 'new') }
    Assert-KsdHash $previous (Get-KsdTextHash 'old')
    Reject { Move-KsdReplacement $stage $target }
    Assert-KsdHash $target (Get-KsdTextHash 'old')
    Write-KsdNew $stage $new (Get-KsdTextHash 'new')
    Move-KsdReplacement $stage $target
    Assert-KsdHash $target (Get-KsdTextHash 'new')
    Assert-KsdAbsent $stage
    Assert-KsdHash $previous (Get-KsdTextHash 'old')
    Assert-KsdHash $lock (Get-KsdTextHash '') 0
    Write-Output 'OK: Windows actual CreateNew/Flush(true)/MoveFileExW replacement; old backup and empty lock preserved.'
} finally { Remove-Item -LiteralPath $root -Recurse -Force }

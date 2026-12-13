$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/Auditar-Kindle.ps1"
function Assert-True($ok) { if (-not $ok) { throw 'test failed' } }
function Reject([scriptblock]$code) {
    $failed=$false
    try { & $code | Out-Null } catch { $failed=$true }
    Assert-True $failed
}
$root = Join-Path ([IO.Path]::GetTempPath()) ('ksd-readonly-'+[Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root | Out-Null
try {
    $p=Join-Path $root 'file.txt'
    [IO.File]::WriteAllText($p,'abc',[Text.Encoding]::ASCII)
    $hash='ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad'
    Assert-True ((Get-KsdHash $p) -ceq $hash)
    Assert-True ((Get-KsdTextHash 'abc') -ceq $hash)
    Assert-KsdHash $p $hash
    Reject { Assert-KsdHash $p ('0'*64) }
    Reject { Get-KsdHash $p 2 }
    Reject { Get-KsdHash $root }
    Reject { Assert-KsdAbsent $p }
    $missing=Join-Path $root 'missing'
    Assert-KsdAbsent $missing
    Reject { Get-KsdHash $missing }
    # Check real published bytes and fail closed on incomplete tree.
    Assert-KsdHash 'ksd-main.lua' '6f95bb47ba2873f3b3d2cda3e0027b3933c1c5de991c2669aa8dfe98d5d6c625'
    Assert-KsdHash 'ksd-manifest.txt' '2a0411e8e468acad4db969943a659e55bca610fa941bb0c0ed3d2ac9908be6e9'
    Assert-KsdHash 'ksd-manifest.sig' '325adbdceb2a7c5ecac16b540b311c36bc72315a715f1843f12238e479dd1eca'
    Reject { Invoke-KsdAudit $root }
    Assert-True ((Get-KsdHash $p) -ceq $hash)
    Assert-True (@(Get-ChildItem -LiteralPath $root -Force).Count -eq 1)
    Write-Output 'OK: Windows PowerShell 5.1 readonly helper tests, pinned stable bytes, incomplete tree blocked.'
} finally {
    Remove-Item -LiteralPath $root -Recurse -Force
}

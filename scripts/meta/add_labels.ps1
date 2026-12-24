<#
.SYNOPSIS
    给 CK 打包用的 SELinux 标签表补条目（新增路径必须补，否则 unlabeled）。

.DESCRIPTION
    往 meta\system_file_contexts 与 meta\system_fs_config 追加条目，幂等：
    重复执行会先移除自己上次追加的同路径行，不会重复堆积，也不会碰原厂条目。

.PARAMETER Meta  含两个表的目录
.PARAMETER Item  形如 "my_stock/app/Foo|dir" 或 "my_stock/app/Foo/Foo.apk|644"
.PARAMETER Label SELinux 标签，默认 system_file

.EXAMPLE
    # 目录
    .\add_labels.ps1 -Meta D:\PortingLab\work\t\meta -Item "my_stock/app/KeKeMarket|dir"
    # 文件
    .\add_labels.ps1 -Meta D:\PortingLab\work\t\meta -Item "my_stock/app/KeKeMarket/KeKeMarket.apk|644"
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$Meta,
    [Parameter(Mandatory = $true)][string[]]$Item,
    [string]$Label = "system_file",
    [string]$Marker = "# ==== user additions ===="
)

$ErrorActionPreference = "Stop"
$fc  = Join-Path $Meta "system_file_contexts"
$fsc = Join-Path $Meta "system_fs_config"
foreach ($p in @($fc, $fsc)) { if (-not (Test-Path -LiteralPath $p)) { throw "缺少 $p" } }

$bk = Join-Path $Meta "_backup_$(Get-Date -Format 'yyyyMMdd_HHmmss')"
New-Item -ItemType Directory -Force -Path $bk | Out-Null
Copy-Item -LiteralPath $fc  -Destination (Join-Path $bk "system_file_contexts") -Force
Copy-Item -LiteralPath $fsc -Destination (Join-Path $bk "system_fs_config")     -Force

$fcLines  = Get-Content -LiteralPath $fc
$fscLines = Get-Content -LiteralPath $fsc

$addFc  = @()
$addFsc = @()

foreach ($it in $Item) {
    $parts = $it.Split("|")
    $rel   = $parts[0].Trim().TrimStart("/") -replace "\\", "/"
    $kind  = if ($parts.Count -gt 1) { $parts[1].Trim() } else { "644" }
    $mode  = if ($kind -eq "dir") { "0755" } else { $kind.PadLeft(4, "0") }

    # 设备绝对路径：/system/<rel>，正则里点号要转义
    $abs   = "/system/" + $rel
    $esc   = $abs -replace '\.', '\.'

    # 幂等：先剔除同路径旧行
    $fcLines  = $fcLines  | Where-Object { $_ -notmatch ("^" + [regex]::Escape($abs) + "(\s|$)") }
    $fscLines = $fscLines | Where-Object { $_ -notmatch ("^" + [regex]::Escape("system/" + $rel) + "(\s|$)") }

    $addFc  += "$esc u:object_r:${Label}:s0"
    $addFsc += "system/$rel 0 0 $mode"
    Write-Host ("[+] {0}  ({1})" -f $abs, $mode) -ForegroundColor Green
}

$enc = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllLines($fc,  ($fcLines  + @($Marker) + $addFc),  $enc)
[System.IO.File]::WriteAllLines($fsc, ($fscLines + $addFsc), $enc)

Write-Host ""
Write-Host ("file_contexts: {0} 行" -f (Get-Content -LiteralPath $fc).Count) -ForegroundColor Cyan
Write-Host ("fs_config    : {0} 行" -f (Get-Content -LiteralPath $fsc).Count) -ForegroundColor Cyan
Write-Host "备份: $bk" -ForegroundColor DarkGray
Write-Host "[提醒] 标签错了的典型症状：应用启动即崩 + logcat 里有 ziparchive Unable to open ... Permission denied" -ForegroundColor Yellow
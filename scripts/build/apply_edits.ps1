<#
.SYNOPSIS
    把仓库里的补丁产物应用到 system 源树（替换文件 / 内置应用 / 写入标识）。

.DESCRIPTION
    只动三类东西：
      1) 用 payload/ 下的补丁文件替换源树里的同名文件（Settings/SystemUI/libcsextimpl/...）
      2) 往 my_stock/app 里放第三方应用（可选，需自行从合法固件提取）
      3) 给 build.prop 的 display.id 加自定义后缀 + 写一个标识文件
    所有被替换的原文件都会先备份到 -BackupDir。

.PARAMETER Root
    PortingLab 根目录，默认 D:\PortingLab

.PARAMETER Src
    system 源树目录（其下应有 system\、my_stock\、my_manifest\ 等）

.PARAMETER Payload
    补丁产物目录，默认 <Root>\payload

.PARAMETER Tag
    版本号后缀，例如 mytag -> CPH2791_17.0.2.301(EX01)_mytag；留空则不改版本号

.PARAMETER Apps
    要内置的第三方应用目录（每个子目录一个 APK），留空则跳过
#>
[CmdletBinding()]
param(
    [string]$Root = "D:\PortingLab",
    [Parameter(Mandatory = $true)][string]$Src,
    [string]$Payload,
    [string]$Tag = "",
    [string]$Apps = "",
    [string]$BackupDir
)

$ErrorActionPreference = "Stop"
if (-not $Payload)   { $Payload   = Join-Path $Root "payload" }
if (-not $BackupDir) { $BackupDir = Join-Path $Root "backup_edits" }
New-Item -ItemType Directory -Force -Path $BackupDir | Out-Null

$sysD = Join-Path $Src "system"

# 目标文件 -> payload 里的文件名
$map = @(
    @{ dst = "system_ext\priv-app\Settings\Settings.apk";   src = "Settings.apk";         desc = "Settings（指纹录入补丁）" },
    @{ dst = "system_ext\priv-app\SystemUI\SystemUI.apk";   src = "SystemUI.apk";         desc = "SystemUI（锁屏提示屏蔽）" },
    @{ dst = "system_ext\lib64\libcsextimpl.so";            src = "libcsextimpl_patch.so"; desc = "libcsextimpl（相机放行）" }
)

$done = 0
foreach ($m in $map) {
    $p = Join-Path $Payload $m.src
    if (-not (Test-Path -LiteralPath $p)) {
        Write-Host ("[跳过] payload 里没有 {0}（{1}）" -f $m.src, $m.desc) -ForegroundColor DarkYellow
        continue
    }
    $dstFull = Join-Path $sysD $m.dst
    if (-not (Test-Path -LiteralPath $dstFull)) { throw "源树缺少目标文件: $dstFull" }
    $bkName = Split-Path $dstFull -Leaf
    $bkPath = Join-Path $BackupDir $bkName
    if (-not (Test-Path -LiteralPath $bkPath)) { Copy-Item -LiteralPath $dstFull -Destination $bkPath -Force }
    Copy-Item -LiteralPath $p -Destination $dstFull -Force
    $h = (Get-FileHash -LiteralPath $dstFull -Algorithm SHA256).Hash
    Write-Host ("[替换] {0}  sha256={1}" -f $m.desc, $h.Substring(0, 16)) -ForegroundColor Green
    $done++
}

# 内置第三方应用（每个子目录一个 APK）
if ($Apps -and (Test-Path -LiteralPath $Apps)) {
    Get-ChildItem -LiteralPath $Apps -Directory | ForEach-Object {
        $apk = Get-ChildItem -LiteralPath $_.FullName -Filter *.apk | Select-Object -First 1
        if (-not $apk) { return }
        $target = Join-Path $Src ("my_stock\app\" + $_.Name)
        New-Item -ItemType Directory -Force -Path $target | Out-Null
        Copy-Item -LiteralPath $apk.FullName -Destination (Join-Path $target $apk.Name) -Force
        Write-Host ("[内置] {0} -> my_stock\app\{0}\{1}" -f $_.Name, $apk.Name) -ForegroundColor Green
        $done++
    }
    Write-Host "[提醒] 新增路径必须补 SELinux 标签，跑 scripts\meta\add_labels.ps1" -ForegroundColor Yellow
}

# 版本号后缀
if ($Tag) {
    $mmPath = Join-Path $Src "my_manifest\build.prop"
    if (-not (Test-Path -LiteralPath $mmPath)) { throw "缺少 $mmPath" }
    $bkPath = Join-Path $BackupDir "my_manifest_build.prop"
    if (-not (Test-Path -LiteralPath $bkPath)) { Copy-Item -LiteralPath $mmPath -Destination $bkPath -Force }

    $mm = Get-Content -LiteralPath $mmPath -Raw
    $mm = [regex]::Replace($mm, '(?m)^(ro\.build\.display\.id(?:\.show)?=)(.+?)(_[\w.-]+)?\r?$', {
        param($m)
        $base = $m.Groups[2].Value -replace '_[A-Za-z0-9.-]+$', ''
        $m.Groups[1].Value + $base + "_" + $Tag
    })
    [System.IO.File]::WriteAllText($mmPath, $mm, (New-Object System.Text.UTF8Encoding($false)))
    Write-Host ("[版本号] 已加后缀 _{0}" -f $Tag) -ForegroundColor Green

    $mark = @"
$Tag edition
=============
这个系统镜像由 $Tag 构建。
构建时间戳: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')
基线: dash / Redmi Turbo 5 Max (2602BRT18C / MT6991)
"@
    $markPath = Join-Path $sysD "etc\$($Tag)_edition.txt"
    [System.IO.File]::WriteAllText($markPath, $mark, (New-Object System.Text.UTF8Encoding($false)))
    Write-Host "[标记] 已写入 /system/etc/$($Tag)_edition.txt" -ForegroundColor Green
    Write-Host "[提醒] 这个新文件也要补 SELinux 标签" -ForegroundColor Yellow
    $done++
}

$entryCount = @(Get-ChildItem -LiteralPath $Src -Recurse -Force -ErrorAction SilentlyContinue).Count
$fileCount  = @(Get-ChildItem -LiteralPath $Src -Recurse -File -Force -ErrorAction SilentlyContinue).Count
$stray      = @(Get-ChildItem -LiteralPath $Src -Recurse -Force -ErrorAction SilentlyContinue -Filter "*.bak*").Count

Write-Host ""
Write-Host ("完成 {0} 项。源树统计: entries={1}  files={2}  残留bak={3}" -f $done, $entryCount, $fileCount, $stray) -ForegroundColor Cyan
Write-Host "[下一步] 若 entries/files 变了，记得同步 build_super.ps1 的期望值" -ForegroundColor Yellow
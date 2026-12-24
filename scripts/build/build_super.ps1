<#
.SYNOPSIS
    打包 system_a EROFS + 合成 super.img（virtual A/B, sparse），并做结构与容量校验。

.DESCRIPTION
    - 硬断言：机型身份属性、arm64-only、无 .bak 残留、main_a 不超上限
    - 软断言（-StrictHashes 打开则变硬）：关键 jar/so 的 SHA256 与"已验证可开机版本"一致
    - 只生成镜像，不刷机、不连设备

.PARAMETER Root        PortingLab 根目录
.PARAMETER Src         system 源树
.PARAMETER Meta        含 system_file_contexts / system_fs_config 的目录
.PARAMETER DashImages  dash 原厂 vendor/odm/dlkm 镜像目录
.PARAMETER Tag         输出目录名后缀 out_<Tag>
.PARAMETER ExpectEntries / ExpectFiles  源树条目数断言（0 表示不检查）
#>
[CmdletBinding()]
param(
    [string]$Root = "D:\PortingLab",
    [Parameter(Mandatory = $true)][string]$Src,
    [Parameter(Mandatory = $true)][string]$Meta,
    [Parameter(Mandatory = $true)][string]$DashImages,
    [Parameter(Mandatory = $true)][string]$Tag,
    [int]$ExpectEntries = 0,
    [int]$ExpectFiles = 0,
    [switch]$StrictHashes,
    [string]$Ck = "D:\CervineKitchen\v0.3.0\Cervine-Kitchen\cervine-kitchen-cli.exe",
    [string]$DumpErofs = "D:\PortingLab\tools\erofs\bin\dump.erofs.exe"
)

$ErrorActionPreference = "Stop"

$bdir   = Join-Path $Root "build"
$sysImg = Join-Path $bdir "system_a_$Tag.img"
$out    = Join-Path $Root "out_$Tag"
$super  = Join-Path $out "super.img"

# dash 的 super 布局（12 GiB 物理分区）
$groupMax = [int64]12873367552
$superSz  = [int64]12874416128

New-Item -ItemType Directory -Force -Path $bdir, $out | Out-Null

Write-Host "============================================" -ForegroundColor Cyan
Write-Host " 构建 $Tag"
Write-Host "   源树 : $Src"
Write-Host "   输出 : $out"
Write-Host "   只生成镜像，不刷机"
Write-Host "============================================" -ForegroundColor Cyan

# ---------- 依赖检查 ----------
$need = @(
    $Ck, $Src, (Join-Path $Meta "system_fs_config"), (Join-Path $Meta "system_file_contexts"),
    (Join-Path $DashImages "vendor.img"), (Join-Path $DashImages "odm.img"),
    (Join-Path $DashImages "vendor_dlkm.img"), (Join-Path $DashImages "odm_dlkm.img"),
    (Join-Path $DashImages "system_dlkm.img")
)
foreach ($p in $need) {
    if (-not (Test-Path -LiteralPath $p)) { throw "缺少必要文件: $p" }
}
$driveLetter = [System.IO.Path]::GetPathRoot((Resolve-Path -LiteralPath $Root).Path).Substring(0, 1)
$freeGb = [math]::Round(((Get-PSDrive $driveLetter).Free) / 1GB, 2)
if ($freeGb -lt 30) { throw "磁盘剩余不足 30 GB（当前 $freeGb GB）" }
Write-Host "[检查] 依赖齐全，剩余 $freeGb GB" -ForegroundColor Green

# ---------- 身份属性硬断言 ----------
function Assert-Prop([string]$text, [string]$key, [string]$value) {
    $pattern = "(?m)^" + [regex]::Escape($key) + "=" + [regex]::Escape($value) + "\r?$"
    if ($text -notmatch $pattern) { throw "属性校验失败：$key 应为 $value" }
}
$mmPath = Join-Path $Src "my_manifest\build.prop"
$mm = Get-Content -LiteralPath $mmPath -Raw
Assert-Prop $mm "ro.product.device" "dash"
Assert-Prop $mm "ro.product.model" "2602BRT18C"
Assert-Prop $mm "ro.product.brand" "Redmi"
Assert-Prop $mm "ro.product.manufacturer" "Xiaomi"
if ($mm -match "(?m)^ro\.product\.(device|vendor\.device|odm\.device|bootimage\.device)=warhol\r?$") { throw "仍是 warhol 设备名" }
if ($mm -notmatch "(?m)^ro\.zygote=zygote64\r?$") { throw "缺少 ro.zygote=zygote64" }
$sysBp = Get-Content -LiteralPath (Join-Path $Src "system\build.prop") -Raw
if ($sysBp -notmatch "(?m)^ro\.product\.cpu\.abilist=arm64-v8a\r?$") { throw "缺少 arm64-only abilist" }
Write-Host "[检查] 机型身份 / zygote64 / arm64 abilist 正确" -ForegroundColor Green

# ---------- 关键文件哈希（软/硬断言） ----------
# 换成你自己"已验证可开机"的基线哈希；仓库默认不强制
$knownHashes = @{
    "system/framework/framework.jar"            = ""
    "system/framework/oplus-services.jar"       = ""
    "system/lib64/libbinder.so"                 = ""
}
foreach ($k in $knownHashes.Keys) {
    if (-not $knownHashes[$k]) { continue }
    $full = Join-Path $Src ($k -replace '/', '\')
    if (-not (Test-Path -LiteralPath $full)) { continue }
    $h = (Get-FileHash -LiteralPath $full -Algorithm SHA256).Hash
    if ($h -ne $knownHashes[$k]) {
        $msg = "{0} 哈希不符：{1}" -f $k, $h
        if ($StrictHashes) { throw $msg } else { Write-Host "[警告] $msg" -ForegroundColor Yellow }
    } else {
        Write-Host "  OK $k" -ForegroundColor DarkGreen
    }
}

# ---------- 源树卫生 ----------
$stray = @(Get-ChildItem -LiteralPath $Src -Recurse -Force -ErrorAction SilentlyContinue -Filter "*.bak*").Count
if ($stray -ne 0) { throw "源树残留 $stray 个 .bak 文件，先清理" }

if ($ExpectEntries -gt 0 -or $ExpectFiles -gt 0) {
    $entryCount = @(Get-ChildItem -LiteralPath $Src -Recurse -Force -ErrorAction SilentlyContinue).Count
    $fileCount  = @(Get-ChildItem -LiteralPath $Src -Recurse -File -Force -ErrorAction SilentlyContinue).Count
    if (($ExpectEntries -gt 0 -and $entryCount -ne $ExpectEntries) -or
        ($ExpectFiles   -gt 0 -and $fileCount  -ne $ExpectFiles)) {
        throw "源树条目数异常：entries=$entryCount（期望 $ExpectEntries），files=$fileCount（期望 $ExpectFiles）"
    }
    Write-Host "[检查] 条目数 entries=$entryCount files=$fileCount" -ForegroundColor Green
}

# ---------- 1/4 EROFS ----------
if (Test-Path -LiteralPath $sysImg) { Remove-Item -LiteralPath $sysImg -Force }
if (Test-Path -LiteralPath $super)  { Remove-Item -LiteralPath $super -Force }

Write-Host "`n[1/4] 打包 system_a EROFS (lz4hc level 9，约 10~20 分钟)..." -ForegroundColor Cyan
$sw = [Diagnostics.Stopwatch]::StartNew()
& $Ck fs pack-erofs $Src $sysImg --config-dir $Meta --name system `
    --compression lz4hc --level 9 --block-size 4096 --volume-name system
if ($LASTEXITCODE -ne 0) { throw "EROFS 打包失败，退出码 $LASTEXITCODE" }
if (-not (Test-Path -LiteralPath $sysImg)) { throw "未生成 $sysImg" }
$sysSize = (Get-Item -LiteralPath $sysImg).Length
Write-Host ("[完成] {0} = {1:N2} GiB，耗时 {2:N1} 分钟" -f (Split-Path $sysImg -Leaf), ($sysSize/1GB), $sw.Elapsed.TotalMinutes) -ForegroundColor Green

if (Test-Path -LiteralPath $DumpErofs) {
    & $DumpErofs -s $sysImg | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "dump.erofs 校验失败" }
    Write-Host "[检查] EROFS 超级块校验通过" -ForegroundColor Green
}

# ---------- 容量预估 ----------
$vendorSize = (Get-Item -LiteralPath (Join-Path $DashImages "vendor.img")).Length
$otherSize  = (Get-Item -LiteralPath (Join-Path $DashImages "odm.img")).Length +
              (Get-Item -LiteralPath (Join-Path $DashImages "vendor_dlkm.img")).Length +
              (Get-Item -LiteralPath (Join-Path $DashImages "odm_dlkm.img")).Length +
              (Get-Item -LiteralPath (Join-Path $DashImages "system_dlkm.img")).Length
$totalUsed = $sysSize + $vendorSize + $otherSize
Write-Host ("[容量] main_a 预计 {0:N2} GiB / 上限 {1:N2} GiB" -f ($totalUsed/1GB), ($groupMax/1GB))
if ($totalUsed -gt $groupMax) { throw ("超出 main_a 上限 {0:N2} GB" -f (($totalUsed - $groupMax)/1GB)) }

# ---------- 2/4 super ----------
Write-Host "`n[2/4] 合成 super.img（dash 原厂 vendor/odm/dlkm，virtual_ab，sparse）..." -ForegroundColor Cyan
& $Ck super pack $super `
    --group main --size $superSz --slot-mode virtual_ab --sparse `
    --part "system_a=$sysImg" `
    --part "vendor_a=$(Join-Path $DashImages 'vendor.img')" `
    --part "odm_a=$(Join-Path $DashImages 'odm.img')" `
    --part "vendor_dlkm_a=$(Join-Path $DashImages 'vendor_dlkm.img')" `
    --part "odm_dlkm_a=$(Join-Path $DashImages 'odm_dlkm.img')" `
    --part "system_dlkm_a=$(Join-Path $DashImages 'system_dlkm.img')"
if ($LASTEXITCODE -ne 0) { throw "super 合成失败，退出码 $LASTEXITCODE" }

# ---------- 3/4 校验 ----------
Write-Host "`n[3/4] 校验 super 元数据与分区尺寸..." -ForegroundColor Cyan
$jsonPath = Join-Path $out "super_inspect.json"
& $Ck --json super inspect $super | Out-File -LiteralPath $jsonPath -Encoding utf8
if ($LASTEXITCODE -ne 0) { throw "super inspect 失败" }
$info = Get-Content -LiteralPath $jsonPath -Raw | ConvertFrom-Json
$ga = $info.groups | Where-Object { $_.name -eq "main_a" }
if (-not $ga) { throw "找不到 main_a 组" }
Write-Host ("main_a: used = {0:N2} GiB, max = {1:N2} GiB" -f ($ga.usedBytes/1GB), ($ga.maximumSize/1GB))
if ($ga.usedBytes -gt $ga.maximumSize) { throw "main_a 超限，禁止刷入" }

$expect = @{
    "system_a"      = $sysSize
    "vendor_a"      = $vendorSize
    "odm_a"         = (Get-Item -LiteralPath (Join-Path $DashImages "odm.img")).Length
    "vendor_dlkm_a" = (Get-Item -LiteralPath (Join-Path $DashImages "vendor_dlkm.img")).Length
    "odm_dlkm_a"    = (Get-Item -LiteralPath (Join-Path $DashImages "odm_dlkm.img")).Length
    "system_dlkm_a" = (Get-Item -LiteralPath (Join-Path $DashImages "system_dlkm.img")).Length
}
foreach ($k in $expect.Keys) {
    $p = $info.partitions | Where-Object { $_.name -eq $k }
    if (-not $p) { throw "缺少分区 $k" }
    if ([int64]$p.sizeBytes -ne [int64]$expect[$k]) { throw "分区 $k 尺寸不符" }
    if ($p.groupName -ne "main_a") { throw "分区 $k 分组错误" }
    Write-Host ("  OK {0} : {1:N2} GiB" -f $k, ($p.sizeBytes/1GB))
}

# ---------- 4/4 清单 ----------
Write-Host "`n[4/4] 计算 SHA256..." -ForegroundColor Yellow
$h = (Get-FileHash -LiteralPath $super -Algorithm SHA256).Hash
"$h  super.img" | Out-File -LiteralPath (Join-Path $out "super.sha256") -Encoding ascii
Write-Host "super.img SHA256 = $h" -ForegroundColor Yellow
Write-Host "`n构建与静态校验通过，未对设备做任何操作。" -ForegroundColor Green
Write-Host "刷机见 docs/03-flash.md"
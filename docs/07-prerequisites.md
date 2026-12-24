# 刷机前置条件

逐项打勾，**任何一项不满足都不要开始**。尤其是第 3、4 条。

## 1. 机型确认

```bash
adb shell getprop ro.product.device      # dash
adb shell getprop ro.product.model       # 2602BRT18C
adb shell getprop ro.product.cpu.abilist # arm64-v8a
adb shell getprop ro.zygote              # zygote64
```

不是这套参数（比如 `warhol`、`OPPO` 厂商），镜像里的断言会拒绝打包；强刷大概率不开机。

## 2. Bootloader 已解锁

```bash
adb reboot bootloader
fastboot getvar unlocked     # 必须是 yes
fastboot getvar secure       # no（用户态安全启动关闭）
```

`unlocked: no` 时 `fastboot flash` 会直接拒绝。

## 3. 回滚包已就位（最重要）

需要一份 **dash 原厂 super**（`super_stock.img`，约 10.28 GB），并且：

```powershell
Get-FileHash .\super_stock.img -Algorithm SHA256   # 记下这个值
```

回滚姿势与刷入完全一样，只是换成这个文件：

```bash
fastboot flash super super_stock.img
fastboot reboot
```

**没有回滚包不要开始。** 移植包卡第一屏时，回滚是唯一能立刻恢复的手段。

## 4. vbmeta / vendor_boot 已就位

首次刷机需要：

| 文件 | 作用 | 什么时候刷 |
|---|---|---|
| `vbmeta_patched/vbmeta.img` | 关闭 AVB 校验，允许非签名 system | 只在第一次 |
| `vendor_boot_port.img` | 引导与 initramfs 适配 | 只在第一次 |

之后迭代只刷 `super`。**如果这两个没刷过，只刷 super 会起不来**（校验不过 → 卡 logo 或直接重启）。

## 5. 有一份"已验证能开机"的基线

新补丁要叠在一个确认能开机的版本上，否则出问题无法区分是"新补丁坏了"还是"基线本来就坏"。

推荐节奏：一次只改一个文件 → 打镜像 → 确认开机 → 再上下一项。

## 6. 数据与备份

- 只刷 `super` **不清** `userdata`，应用、照片、聊天记录都在
- 以下操作会清数据：`fastboot -w`、刷 `userdata`、部分机型的首次 `erase`
- 首次折腾前，把重要数据（相册、微信/QQ 记录）另存一份到 PC

## 7. PC 环境

| 需要 | 说明 |
|---|---|
| Windows + PowerShell 7 | 脚本用了 pwsh 语法（`&&`、三元） |
| Cervine Kitchen v0.3.0 | `cervine-kitchen-cli.exe`，打包核心 |
| `dump.erofs` | 校验 EROFS（可选但强烈建议） |
| platform-tools | `adb` / `fastboot` |
| Python 3.9+ & `capstone` | 跑二进制补丁脚本 |
| 磁盘 ≥ 60 GB | 一次迭代：system 镜像 6.8 GB + super 11 GB + 旧版本若干 |

## 8. 设备状态

- [ ] 电量 > 50%（刷 11 GB 要 4–5 分钟，中途断电风险高）
- [ ] 用能传数据的线（劣质线会在刷写中途掉设备）
- [ ] USB 调试已开、`adb root` 可用（抓日志、热挂补丁都要）
- [ ] 关掉手机的"自动更新"，避免刷完被厂商更新覆盖

## 9. 心理准备：三个已知的坑

| 坑 | 表现 | 应对 |
|---|---|---|
| `fastbootd` 起不来 | `fastboot reboot fastboot` 报 `Failed to boot into userspace fastboot` | 回 bootloader 直接刷 super（[03-flash.md](03-flash.md)） |
| 新路径不补 SELinux 标签 | 应用启动即崩、`LoadedApk.getAssets()` NPE | 跑 `scripts/meta/add_labels.ps1` |
| 源树条目数变化 | 打包脚本断言失败 | 同步更新 `-ExpectEntries/-ExpectFiles` |

## 10. 最小可行流程（首次）

```
确认机型 → 解锁 BL → 备份数据 → 准备好回滚包
   → 刷 vbmeta_patched（一次）
   → 刷 vendor_boot_port（一次）
   → 刷 super
   → 开机等 sys.boot_completed=1
   → 五项自检（见 03-flash.md 第五节）
```

任何一步失败：**先刷回滚包**，回到能用的状态再查。
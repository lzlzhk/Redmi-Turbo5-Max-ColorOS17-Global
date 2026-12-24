# 设备与基线

## 目标设备

| 项 | 值 |
|---|---|
| 代号 | `dash` |
| 机型 | Redmi Turbo 5 Max |
| 认证型号 | `2602BRT18C` |
| SoC | MT6991（天玑 9500s） |
| 原系统 | HyperOS 4.0.5.0 |
| 架构 | arm64-only（`ro.product.cpu.abilist=arm64-v8a`，`ro.zygote=zygote64`） |
| 存储 / 内存 | 512 GB / 16 GB（按实际机型） |

## 移植源

| 项 | 值 |
|---|---|
| 来源机型 | `warhol` / CPH2791（OPPO 系，Find X9 Pro） |
| 起点镜像 | `super_coloros_global_301.img`，来自 [warhol-coloros17-port](https://github.com/cjosman/warhol-coloros17-port)（wasp0001 / cjosman，MIT） |
| 起点镜像 SHA-256 | `801981d83384652d72be095394ffa2ab4c32301b4ea0d68912e0d06a42bd9043` |
| ColorOS 版本 | 17.0.2.301（EX01 全局版） |
| `ro.build.version.oplusrom` | `V17.0.0` |
| 底包分支 | 海外 EX01 与国行 CN01 都试过 |

> 注意：起点镜像里的 `libcsextimpl.so` 已带上游的 cam6 相机补丁（SHA-256 `3DEC0225…`，非纯原厂），
> 详见 [04-fixes/camera-eviction](04-fixes/camera-eviction.md) 第 3.1 节。

> 踩坑记录：**CN01（PNA110）底包在这台机器上刷完卡第一屏、且 adb/fastboot 都不枚举**，两次复现；最终路线是"海外 EX01 底座 + dash 原厂 vendor/odm"，只替换 `system`。见 [CHANGELOG](../CHANGELOG.md) 的 v5/v6 条目。

## 验证过的关键属性

打包脚本会对这些做断言，防止"打错包直接变砖"：

```
ro.product.device / name            = dash
ro.product.model                    = 2602BRT18C
ro.product.brand                    = Redmi
ro.product.manufacturer             = Xiaomi
ro.product.vendor.device / odm.device / bootimage.device = dash
ro.zygote                           = zygote64
ro.product.cpu.abilist              = arm64-v8a
```

反面断言（出现即停止打包）：`warhol` 设备名、`manufacturer=OPPO`。

## 环境

- Windows + PowerShell 7（脚本用了 `&&`/三元等 pwsh 语法）
- Cervine Kitchen v0.3.0（`cervine-kitchen-cli.exe`）
- `dump.erofs`（校验 EROFS 超级块）
- platform-tools（adb / fastboot）
- Python 3 + `capstone`（二进制补丁脚本用）
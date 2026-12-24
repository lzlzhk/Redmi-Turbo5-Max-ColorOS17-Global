# 构建

## 前置检查（脚本内置）

1. 所有依赖文件存在（源树、meta 两表、dash 五个原厂镜像、`vendor_boot_port.img`、`vbmeta_patched/vbmeta.img`）
2. 磁盘剩余 ≥ 30 GB
3. 机型身份属性全部正确（见 [00-device.md](00-device.md)）
4. 关键 jar / so 的 SHA256 与"已验证可开机版本"一致
5. 源树里没有 `*.bak*` 残留（有就停，因为会一起打进镜像）
6. `entries` / `files` 条目数与预期一致

第 6 条最容易被忽略：**每次往源树加/删文件，条目数就会变**，不更新断言会误报或漏报。v26 的值是 `entries=13942 / files=10777`。

第 4 条对二次开发者不友好（哈希是个人基线），所以仓库里的脚本用 `-StrictHashes:$false`（默认关）降级为警告，只保留结构与容量类硬断言。**给你自己的基线做首次可开机验证时，建议打开。**

## 常见失败

| 现象 | 原因 | 处理 |
|---|---|---|
| `lpmake` 退出码非 0 | main_a 超 11.99 GiB | 减东西，或算清楚 `system+vendor+odm+dlkm` |
| `dump.erofs` 校验失败 | 打包中断 / 磁盘满 | 删掉半成品重打 |
| 刷完起不来但 adb 能进 recovery | 少了某个 jar/so 的依赖 | 回到上一版 super，逐个补丁二分 |
| 应用启动即崩、`LoadedApk.getAssets()` NPE | 新路径没补 SELinux 标签 | [selinux-labels.md](04-fixes/selinux-labels.md) |

## 二次开发的建议节奏

1. 先只改**一个**文件，打出镜像，确认能开机 —— 建立"改动-开机"的基线
2. 再上功能补丁，一次一个
3. 每个补丁都在 `payload/` 留一份产物 + 记录哈希，便于回滚和 diff
4. 每次刷机前确认 `out_stock_rollback/super_stock.img` 可用

## 目录约定（本仓库脚本默认）

```
D:\PortingLab\
  work\<tree>\system        源树
  work\<tree>\meta          system_file_contexts / system_fs_config
  work\<tree>\build\        system_a_*.img
  <dash 原厂镜像目录>\       vendor.img odm.img vendor_dlkm.img odm_dlkm.img system_dlkm.img
  out_<tag>\                super.img / super.sha256 / vendor_boot_port.img / vbmeta_patched\
  payload\                  你自己的补丁产物（不入库）
```

用 `-Root` 参数可以改根目录，脚本里没有别的硬编码。
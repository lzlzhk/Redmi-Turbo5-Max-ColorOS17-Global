# 刷机与回滚

## 一、先确认能回滚

回滚包是 **dash 原厂 super**（`super_stock.img`，约 10.28 GB），用同样的方式刷回去即可。没有它就不要开始。

## 二、fastbootd 起不来怎么办

本机实测：`adb reboot fastboot` 会停在 **bootloader**（`getvar is-userspace` 返回 `no`）；再 `fastboot reboot fastboot` 直接报：

```
Failed to boot into userspace fastboot; one or more components might be unbootable.
```

原因是 recovery/fastbootd 那套 ramdisk 在这套移植环境下不可用。但 bootloader 把 super 当**原始分区**暴露，可以直接刷：

```powershell
fastboot getvar partition-size:super     # 0x300000000 = 12 GiB raw
fastboot getvar max-download-size        # 0x8000000 = 128 MB，fastboot 会自动分片
fastboot flash super super.img
fastboot reboot
```

实测量级：`super.img` 11.06 GB / sparse 83 片，**268 秒**，每片 `Writing OKAY`。中途出现这一行是正常的、可以忽略：

```
Warning: skip copying super image avb footer due to sparse image.
```

## 三、只刷 super 会清数据吗

不会。`super` 里只有 `system/vendor/odm/dlkm`，`userdata` 是独立分区。所以功能迭代阶段可以反复只刷 super，保留应用与设置。

要清数据必须显式 `fastboot -w` 或刷 `userdata`，本仓库脚本不包含这两步。

## 四、首次刷机的完整顺序

1. 原厂回滚包就位，确认 `super_stock.img` 的 SHA256
2. `fastboot flash vbmeta`（用 `vbmeta_patched/vbmeta.img`，关闭校验）——只有第一次需要
3. `fastboot flash vendor_boot`（`vendor_boot_port.img`）——只有第一次需要
4. `fastboot flash super super.img`
5. `fastboot reboot`，等 `sys.boot_completed=1`

## 五、刷完自检清单

```bash
adb shell getprop ro.build.display.id          # 期望后缀带自定义标记
adb shell getprop sys.boot_completed           # 1
adb shell dumpsys window | grep mCurrentFocus  # 桌面正常
adb shell pidof cameraserver                   # 相机服务在
adb shell "mount | grep -c bind"               # 没有任何热挂载残留
```

## 六、如果刷完卡第一屏

- 有 adb：`adb logcat` 看 `system_server` 是否在反复重启（多半是某个 APK 扫描失败 → 见 `privapp` 权限白名单问题）
- 没有 adb：直接刷回滚包，不要在现场反复试
- 反复重启但能进 bootloader：说明 boot 链路正常，只是 system 内容有问题，回滚即可
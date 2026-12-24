# SELinux 标签：新增路径必须登记（很坑，但很常见）

## 症状

往 `my_stock/app/` 里放了一个原厂 APK，`pm list packages` 能看到，但一启动就崩：

```
FATAL EXCEPTION: main
java.lang.RuntimeException: Unable to instantiate application com.heytap.cdo.client.CdoApplication
Caused by: java.lang.NullPointerException:
  Attempt to invoke virtual method 'android.content.res.AssetManager
  android.content.res.Resources.getAssets()' on a null object reference
    at android.app.LoadedApk.getAssets(LoadedApk.java:1627)
```

日志里真正的线索在前面几行：

```
W ResourcesManager: failed to preload asset path '/my_stock/app/KeKeMarket/KeKeMarket.apk'
W ziparchive: Unable to open '/my_stock/app/KeKeMarket/KeKeMarket.apk': Permission denied
W PackageManager: Failure retrieving resources for com.heytap.market
```

## 根因

`meta/system_file_contexts` 是**逐路径精确表**。原厂只登记了：

```
/system/my_stock/priv-app/KeKeMarket/KeKeMarket\.apk u:object_r:system_file:s0
```

而我们放在了 `my_stock/app/KeKeMarket/` —— 新路径没有条目，打包后标签是：

```
-rw-r--r-- 1 root root u:object_r:unlabeled:s0  /my_stock/app/KeKeMarket/KeKeMarket.apk
```

`unlabeled` 连 system_server 都打不开，于是 `Resources` 为 null，`LoadedApk.getAssets()` NPE。

> 注意：**替换同名文件不需要补标签**（路径已登记），只有**新增路径**才要。这也是为什么 v24 → v25 只有"加应用"这一步出了问题，而替换 Settings/SystemUI/so 都没事。

## 改法

两张表各加几行（用 [scripts/meta/add_labels.ps1](../../scripts/meta/add_labels.ps1)）：

```
# meta/system_file_contexts
/system/my_stock/app/KeKeMarket u:object_r:system_file:s0
/system/my_stock/app/KeKeMarket/KeKeMarket\.apk u:object_r:system_file:s0
/system/system/etc/lz727_edition\.txt u:object_r:system_file:s0

# meta/system_fs_config
system/my_stock/app/KeKeMarket 0 0 0755
system/my_stock/app/KeKeMarket/KeKeMarket.apk 0 0 0644
system/system/etc/lz727_edition.txt 0 0 0644
```

路径写法（两表不同，别搞混）：

| 表 | 形态 | 例子 |
|---|---|---|
| `system_file_contexts` | 设备绝对路径，点号要转义 | `/system/my_stock/app/X/X\.apk` |
| `system_fs_config` | 去掉开头斜杠 + uid gid mode | `system/my_stock/app/X/X.apk 0 0 0644` |

## 为什么不放 priv-app

`priv-app` 会触发特权权限白名单校验。这个 APK 声明了 106 个权限（含 `INSTALL_PACKAGES`、`DELETE_PACKAGES`、`WRITE_SECURE_SETTINGS`），且**证书与移植包系统签名不同**，没配 `privapp-permissions` 时 system_server 扫描会抛异常，**有开机循环风险**。

放 `app/` 是"能被扫描到 + 不校验特权权限"的安全区。代价就是要自己补标签。

## 验证

```bash
adb shell ls -lZ /my_stock/app/KeKeMarket/KeKeMarket.apk
# 期望 ... u:object_r:system_file:s0
adb shell am start -n com.heytap.market/.activity.MainActivity
adb shell pidof com.heytap.market      # 要有 PID
adb shell dumpsys window | grep mCurrentFocus
# 期望 com.heytap.market/com.heytap.market.activity.MainActivity
```

## 教训

看到 `LoadedApk.getAssets()` 空指针，**不要**先怀疑 APK 坏了、签名不对、ABI 不对。先 `ls -lZ` 看一眼标签，再 `grep` 一下 `ziparchive: Unable to open`。
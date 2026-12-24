# 变更记录

版本号只代表"一次完整镜像迭代"，同一版本内可能包含多个补丁。

## v26
- 修复 `my_stock/app` 下新增应用的 **SELinux 标签**（`unlabeled` → `system_file`），应用商店不再启动即崩
- 内容与 v25 相同，仅 `meta` 两张表各加 5–6 行

## v25
- `Settings.apk`：指纹录入完成判定改读 HAL 真实 `remain`
- `SystemUI.apk`：屏蔽锁屏"手指移开过快"提示
- `libcsextimpl.so`：`customIntelligentEviction` 三处恒放行 —— **修复相机拍照后闪退**
- 内置 OPPO 应用商店 / 主题商店（`my_stock/app`，非 priv-app）
- `ro.build.display.id` 加自定义后缀 + 写入标识文件

## v24
- 维护版本：继承 v23，作为后续补丁的稳定底座（相机/移动数据/通信共享 HAL 已在位）

## v23
- 维护版本：整理 v22 的 `commcenterd` 集成，补 `service_contexts` 映射

## v22
- 引入 OPPO `commcenterd`（`vendor.oplus.hardware.communicationcenter` HAL）
- `libbinder.so`：`Stability::requiresVintfDeclaration` 恒返回 false，绕过 servicemanager 的 VINTF 声明校验（否则注册被拒，返回 -3）

## v21
- `oplus-services.jar` 打 `OplusSohCompat`：电池健康读真实 `charge_full / charge_full_design`

## v18
- 网络加速模块 `oplus_network_vnet.ko` 提取并对齐加载

## v14
- 稳定底座：相机预览/拍照、移动数据、WiFi、指纹录入均可用

## v11–v13
- v11：`framework.jar` 补 `android.media.AudioParaManger` 存根 → 录像不再秒退
- v12：录像停止流程修复
- v13：1080p / 4K60 录制可用

## v10
- 相机预览 + 拍照打通（小米相机 `com.android.camera` 设为默认）

## v9
- 电话相关 jar 修复（`oplus-telephony-common.jar` + `fsv_meta`）

## v7–v8
- 回到 v4 可开机底座，改机型身份属性；**只刷 super**（不清数据），移动数据恢复

## v5–v6
- 尝试国行 `PNA110` 底包（`17.0.2.301 CN01`）
- 结果：**卡第一屏，且 adb/fastboot 均不枚举**，两次复现 → 判定 PNA110 系统层与 dash 原厂底层早期不兼容，放弃该分支

## v4
- 第一个能开机的版本（海外 EX01 底座 + dash 原厂 vendor/odm）
- 遗留：移动数据报 `SYS_NV_SIG_ERR_IND`、相机打不开、指纹无法录入、人脸识别失败、处理器/电池/存储容量显示异常
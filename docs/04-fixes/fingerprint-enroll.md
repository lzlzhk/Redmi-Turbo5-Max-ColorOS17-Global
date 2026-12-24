# 指纹：录入卡住 / 录不满 / 完成页不弹

## 现象

- 手指反复抬按，进度条走到一半就不动，或"录了没反应"
- 有时界面直接退回上一级，但**指纹其实已经录进 HAL 了**
- 系统日志里 HAL 侧计数其实是增长的

## 根因

ColorOS 的指纹录入页把"是否录满"绑定在 **UI 自己那条 SVG 动画回调**上，而不是 HAL 的真实剩余次数。移植到非 OPPO 机型后，HAL 是小米的（`libmiface` 系），回调链不完整，于是：

- HAL：`remain` 已经 0（录满）
- UI：等不到动画回调 → 认为没完成 → 卡住 / 超时 / 直接退出

## 改法（思路）

在 `Settings.apk` 的指纹录入逻辑里，把**完成判定改成读 HAL 的真实 `remain == 0`**，不要再依赖动画回调。

要点：

1. **不要**打开 QFP（高通/厂商私有）那套 `enable_fd` 之类的开关，会引入另一条不稳定链路
2. 判定放在"每次按压回调"里做一次比较，成本极低
3. 进度动画可以照旧，但**完成**只看 `remain`

产物：`Settings_v9.apk`（哈希见 `build_super.ps1` 的断言表）。补丁是手工 smali/dex 修改，暂无可复现脚本 —— **欢迎补一个脚本化版本（PR 目标）**。

## 验证

1. 录入：按住手指，动画随每次按压推进，最后能进"完成"
2. 锁屏：息屏后按压能解
3. 反例：把 APK 换回原版，录入会重新卡住（说明补丁确实是因）

## 遗留

- 解锁**灵敏度一般**（要按得比较正），怀疑和小米 HAL 的 `enroll` 模板质量有关
- 录入过程中会**一直振动**直到超时（个别情况下才正常结束）

见 [已知问题](../05-known-issues.md)。

## 附：热替换姿势

```bash
adb push Settings_v9.apk /data/local/tmp/
adb shell "su -c 'mount --bind /data/local/tmp/Settings_v9.apk /system_ext/priv-app/Settings/Settings.apk'"
adb shell am force-stop com.android.settings
```

验证完想固化就替换源树里的同名文件（**不要**新建路径，否则要补 SELinux 标签）。
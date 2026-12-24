# 已知问题 / 待接手

按"能不能被外人接手"排序。

## 1. 一碰互联（NFC 碰一碰）——高优先级

**现象**：手机碰平板能触发，随后提示"操作失败"。

**已查到的证据**：手机侧发出的 SELECT AID 是 `...4F50504F2E434F4D`，平板回 **`6A82`**（ISO 7816 标准错误："指定的应用不存在"）。

**结论**：手机侧该发的都发了，是**平板侧没有注册这个应用对应的卡模拟服务**来应答。

**要做什么**：
1. 在平板（一加平板 2 Pro，ColorOS 17 原厂）上确认 NFC 开关、以及"碰一碰/互联"里对应的服务是否启用
2. 平板侧用 `dumpsys nfc` / `logcat -s NfcService` 抓一次碰触，看有没有走到 host card emulation 注册
3. 若平板确实没注册，检查是不是需要登录 OPPO 账号 / 需要同账号绑定才注册 HCE 服务

**别急着下"平板没这硬件"的结论** —— 平板有 NFC，位置在触摸板上。

## 2. 通信共享卡在"网络共享已断开"

见 [fixes/communication-sharing.md](04-fixes/communication-sharing.md)。HAL 活着（`commcenterd_hal` 进程在），坏在 UI 状态机。

## 3. 人脸解锁

**现象**：录入能进，录完也存了，但**解锁不通过**。

**已知线索**：`AidlSession.hasContextMethods()` 相关分支。两条候选路线：

- **A**：改 `services.jar`，强制走 v4 那套 session 接口（已验证可编译，未实测）
- **B**：给 `libmiface.so` 加 `session_v1` 空壳导出（风险更低，但要写 so）

优先级低（指纹可用），欢迎接手。

## 4. 指纹：灵敏度与振动

- 解锁要按得比较正，偏一点不解
- 录入过程中会**一直振动到超时**，个别情况才正常结束
- 上一版的"动画随按压推进"是对的，现在偶发不同步

方向：查小米指纹 HAL 的 `enroll` 回调节流，以及 Settings 侧对 `onEnrollResult` 的振动触发条件（可能按"每次回调"而不是"进度变化"）。

## 5. fastbootd 不可用

`fastboot reboot fastboot` 报 `Failed to boot into userspace fastboot`。目前用 bootloader 直接刷 super 绕过（[03-flash.md](03-flash.md)）。

**根因未查**：可能是移植环境里 recovery ramdisk 与 vbmeta 的组合问题。谁修好这个，刷机体验会好很多（fastbootd 支持 `fastboot flash` 逻辑分区、`fastboot wipe-super` 等）。

## 6. 相机补丁的全局副作用

`customIntelligentEviction` 三处恒放行 = 取消"同 App 多摄抢占"。意味着两个应用理论上可以同时占相机。需要更精细策略的话，应该改成"仅放行同包名第二路"，而不是全放。

## 7. 内置 OPPO 应用无法自更新

应用商店/主题商店是从国行固件里取的 APK，放 `my_stock/app` 且**非系统签名**。商店自身的"检查更新"可能装不上新版本（签名/权限差异）。功能上不影响装别的应用。

## 8. 版本号带自定义后缀

`ro.build.display.id` 加了 `_lz727` 后缀。没有 OTA 场景，实测无副作用；如果你接 OPPO 的升级检查，可能会被判版本异常。
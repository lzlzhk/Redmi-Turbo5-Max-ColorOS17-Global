# 相机：拍照后闪退（最完整的一例）

**现象**：用小米相机拍一张，照片刚落下，App 直接退回桌面。录像正常，预览正常，只有"拍完"会退。

## 1. 先看时序，不要先猜

关键日志（cameraserver + App 混排）：

```
MockCameraImageReceiver-5  openCamera(camera id 5)     ← 拍照后 mivi 二次处理去开 5 号
17.999  Camera2ClientBase: Camera 4: Shutting down     ← 1 ms 内，4 号会话被拆
18.100  Stop camera streaming for com.android.camera
18.145  disconnect: Disconnected client for camera 4
        App: onCameraAbnormal(cameraId=4, error=1) → Camera.finish()
```

结论：**不是 App 关的**（App 日志只有被动的 `onDisconnected` / `onClosed`，全程没有主动 `closeCamera(4)`），是相机服务层面把 4 号会话拆了。相机 id：`4` = 主摄，`5/6` = mivi mock 相机。

## 2. 排除掉的两个方向

| 假设 | 做法 | 结果 |
|---|---|---|
| AOSP 的"资源冲突驱逐" | 把 `CameraState::getConflicting()` 改成恒返回空 vector，bind mount 生效、重启 cameraserver | 行为完全不变，且整段日志**一条 evict 都没有** → 无效，已回退 |
| `clearStreamingRequest` 返回 `-ENOSYS` 导致异常 | 把返回值改成 `OK` | 只消掉了 `CameraAccessException`，App 仍退出 |

（这两个无效补丁的脚本留在仓库外，请不要重复尝试。）

## 3. 真凶：ColorOS 的"智能驱逐"

ColorOS 在 cameraserver 外挂了一个扩展库：

```
/system_ext/lib64/libcsextimpl.so      1,705,024 字节
源码对应 vendor/oplus/frameworks/cameraservice/platform/CameraServiceExtImpl_mtk.cpp
```

它把"同一个 App 开第二个相机"当成抢占，**静默拆掉第一个会话、不打任何日志**。函数：

```cpp
bool CameraServiceExtImpl_mtk::customIntelligentEviction(int cameraId, const String16& pkg);
bool CameraServiceExtImpl::customIntelligentEviction(...);
bool CameraServiceExtImpl::customSaveIntelligentEviction(...);
```

返回值语义从反汇编里读出来：日志中 "return busy" 分支是 `mov w24, wzr` → 返回 **false**，所以 **true = 放行**。

### 3.1 上游已有同类补丁（重要）

起点镜像是 [warhol-coloros17-port](https://github.com/cjosman/warhol-coloros17-port)（wasp0001 / cjosman，MIT）发布的
`super_coloros_global_301.img`。它的 `patches/camera/patch_cam6.py` 已经改过同一个函数：

- 上游改的是 `0x8c98c` 与 `0x11594c`，用 ADR 取到 feature 开关、把 "Camera ID 6 的 eviction" 默认关掉；
- 上游 `cam6.sh` 里记录的原始摘要 `0558bfed…`、补丁后摘要 `3dec0225…`。

所以**本项目拿到的 `libcsextimpl.so`（SHA-256 `3DEC0225…`）并不是纯原厂文件，而是上游已打过 cam6 补丁的版本**。
在 dash 上它不够用：dash 的相机 id 布局不同（4 = 主摄，5/6 = mivi mock），拍照后 5 号起来仍会把 4 号拆掉。
因此这里改为**入口级恒放行**（见下节），两套改法可以叠加，本项目这版已包含上游改动。

## 4. 改法

三处入口各写 `bti c ; mov w0,#1 ; ret`：

| 偏移 | 符号 |
|---|---|
| `0x115900` | `CameraServiceExtImpl_mtk::customIntelligentEviction` |
| `0x08c8d0` | `CameraServiceExtImpl::customIntelligentEviction` |
| `0x079c40` | `CameraServiceExtImpl::customSaveIntelligentEviction` |

```asm
5f2403d5    bti c
20008052    mov w0, #1
c0035fd6    ret
```

原字节断言：入口必须是 `5f2403d5`（bti c），否则脚本停止（防止打错版本）。

脚本：[scripts/patches/patch_libcsextimpl.py](../../scripts/patches/patch_libcsextimpl.py)

## 5. 验证

热挂（`mount --bind` 补丁版 → `setprop ctl.stop/start cameraserver`）后：

- 单拍 1 张 + 连拍 3 张，4 张全部落盘
- `onCameraAbnormal` 计数 **0**
- `Camera 4: Shutting down` **消失**
- camera 4 与 camera 5 可以同时存在
- App 始终保持前台

固化进镜像后（v25/v26）复测同样通过。

## 6. 副作用（必须知道）

这等于**全局取消"同 App 多摄抢占"**：理论上两个应用可以同时占用相机。日常无感，但如果哪天遇到"相机被别的 App 占着"，记得是这个补丁。

## 7. 可以直接抄的排查套路

1. 先给"谁关的"定性：是被动断开（`onDisconnected`）还是主动关闭（`closeCamera`）
2. 用时间戳看"第二个会话起来"和"第一个会话被拆"的间隔——1 ms 级说明是服务端策略，不是 App 逻辑
3. AOSP 源码路径先排除（`handleEvictionsLocked` / `getConflicting` / `clearStreamingRequest`）
4. **查厂商外挂库**：`ls /system_ext/lib64 | grep -i <子系统>`，反汇编找 `custom*`、`*ExtImpl*` 一类符号
# 进度看板

更新于 v26。状态口径：✅ 已完成（实测通过） / ⚠️ 部分 / 🔄 进行中或待接手 / ⏸ 暂缓。

## 总览

| 阶段 | 目标 | 版本 | 状态 | 卡点 |
|---|---|---|---|---|
| P1 | 能开机 | v4 | ✅ | — |
| P2 | 通信底座（SIM/数据/电话） | v7–v9 | ✅ | — |
| P3 | 相机全链路 | v10–v13 | ✅ | — |
| P4 | 硬件读数（vnet/电池） | v18–v21 | ✅ | — |
| P5 | OPPO 服务栈（通信共享） | v22–v24 | ⚠️ | UI 私有状态机 |
| P6 | 体验修补（指纹/提示/相机/商店） | v25–v26 | ✅ | 指纹灵敏度待优化 |
| P7 | 互联闭环（一碰 / 共享） | — | 🔄 | 缺对端配合 |
| P8 | 人脸解锁 | — | ⏸ | 优先级低 |

粗算：**核心日用 ~85%**（P1–P4、P6 全绿，P5 半通），**互联类 0/2**。

---

## 逐项明细

### ✅ P2 通信底座

| 项 | 做法 | 验证 |
|---|---|---|
| 机型身份 | `my_manifest/build.prop` 改 `ro.product.device/model/brand/manufacturer`，去 warhol 残留 | `getprop ro.product.model` = 2602BRT18C |
| 移动数据 | 底包从 CN01 换回 EX01，只刷 super 不动数据 | `SYS_NV_SIG_ERR_IND` 消失，5G 可上网 |
| 电话 | `oplus-telephony-common.jar` + `fsv_meta` 修复 | 来电/去电正常 |

### ✅ P3 相机

| 项 | 做法 | 文档 |
|---|---|---|
| 预览 / 拍照 | 小米相机设为默认，OPPO 相机 `pm disable-user` | — |
| 录像秒退 | `framework.jar` 补 `android.media.AudioParaManger` 存根 | [fixes/audio-param-stub.md](04-fixes/audio-param-stub.md) |
| 拍照后退桌面 | `libcsextimpl.so` 三处 `customIntelligentEviction` 放行 | [fixes/camera-eviction.md](04-fixes/camera-eviction.md) |
| 1080p / 4K60 | HAL session 能力打通 | — |

### ✅ P4 硬件读数

| 项 | 做法 | 文档 |
|---|---|---|
| 网络加速模块 | 提取 `oplus_network_vnet.ko` 并对齐 vermagic | [fixes/vnet.md](04-fixes/vnet.md) |
| 电池健康 | `oplus-services.jar` 打 `OplusSohCompat`，读 `charge_full/design` | [fixes/soh-battery.md](04-fixes/soh-battery.md) |

### ⚠️ P5 OPPO 服务栈

| 子项 | 状态 | 证据 |
|---|---|---|
| `commcenterd` 进 system | ✅ | `ps -A` 有 `commcenterd_hal` |
| 绕过 VINTF 声明校验 | ✅ | `libbinder.so` `requiresVintfDeclaration` 恒 false |
| `service_contexts` 映射 `hal_radio_service` | ✅ | 不再被 SELinux 拒 `dlopen` |
| UI 状态机握手 | ❌ | 点"恢复"后日志在"对端能力查询"处断掉 |

下一步：打开 UI 服务与 commcenterd 的详细日志，对照一台功能正常的一加手机走一遍握手，定位分叉点。

### ⚠️ P6 体验修补

| 子项 | 状态 | 备注 |
|---|---|---|
| 指纹录入完成判定 | ✅ | 改读 HAL 真实 `remain` |
| 锁屏"手指移开过快" | ✅ | SystemUI 去提示 |
| 内置 OPPO 应用商店 / 主题商店 | ✅ | 放 `my_stock/app`，界面与搜索正常 |
| 新路径 SELinux 标签 | ✅ | `unlabeled` → `system_file` |
| 指纹解锁灵敏度 | ⚠️ | 要按得正；偏一点不解 |
| 录入振动 | ⚠️ | 会一直振到超时 |

### 🔄 P7 互联闭环

| 子项 | 状态 | 已知 |
|---|---|---|
| 一碰互联 | ❌ | 手机发 SELECT AID，平板回 `6A82` |
| 通信共享 | ❌ | 同 P5 状态机 |
| 互传（文件） | ✅ | 双向可用 |
| 投屏（镜像） | ✅ | 画面正常 |

### ⏸ P8 人脸

- 录入可完成并落盘，解锁不通过
- 两条路线：改 `services.jar` 走 v4 session 接口 / 给 `libmiface.so` 加 `session_v1` 空壳
- 指纹可用，所以优先级压在最后

---

## 想做贡献从哪开始

| 难度 | 任务 | 需要什么 |
|---|---|---|
| ★ | 补一个 smali/dex 补丁脚本（Settings 指纹、SystemUI 提示） | apktool + 一点 smali |
| ★ | 把 `fastbootd` 起不来的根因查清 | 一台可反复刷的机器 + vbmeta 知识 |
| ★★ | 指纹振动/灵敏度 | 小米指纹 HAL 回调节流 |
| ★★ | 通信共享状态机 | 一台功能正常的 OPPO 机对照 |
| ★★★ | 一碰互联 `6A82` | 平板侧配合（NFC HCE 注册） |
| ★★★ | 人脸解锁 | 二进制逆向 or so 空壳 |
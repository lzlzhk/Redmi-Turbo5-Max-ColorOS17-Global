# Redmi Turbo 5 Max · ColorOS 17 Global 

把 **ColorOS 17**（warhol / CPH2791 基线）移植到 **Redmi Turbo 5 Max**（代号 `dash`，型号 `2602BRT18C`，MT6991 / 天玑 9500s）的**方法、脚本与排障记录**。

[![状态](https://img.shields.io/badge/状态-可使用-brightgreen)]() [![版本](https://img.shields.io/badge/镜像-v26-blue)]() [![不含固件](https://img.shields.io/badge/仓库-不含固件与APK-lightgrey)]()

> 这里没有"一键刷机包"。仓库只放**怎么改**：脚本、偏移、日志证据、踩坑记录。固件与厂商 APK 请自行从你合法持有的设备/固件中提取。

---

## 能用

一句话：**能用**。日常通讯、拍照、影音、文件互传都没问题；互联类功能（投屏等部分可用）通信共享、一碰互联还没打通，人脸解锁不能用。其他未知bug。

| 场景 | 状态 | 备注 |
|---|---|---|
| 打电话 / 短信 / 双卡 | ✅ | |
| 移动数据 / 5G | ✅ | v4 之后需机型身份补丁，否则报 `SYS_NV_SIG_ERR_IND` |
| WiFi / 蓝牙 / 热点 | ✅ | |
| 拍照 / 连拍 | ✅ | 需相机放行补丁，否则拍完退回桌面 |
| 录像 / 1080p / 4K60 | ✅ | 需 `framework.jar` 补 `AudioParaManger` 存根 |
| 指纹解锁 | ✅ 可用 | 录入能完成；解锁灵敏度一般，要按得比较正，有点bug但能用 |
| 人脸解锁 | ❌ | 能录入，解锁不通过 |
| 影音 / 应用安装 / 应用商店 | ✅ | 内置 OPPO 应用商店可正常搜索安装 |
| 文件互传 | ✅ | |
| 手机投屏（镜像到平板/PC） | ✅ | 画面正常 |
| 通信共享（网络/通话/短信） | ⚠️ 部分 | HAL 已注册，UI 状态机卡在"已断开" |
| 一碰互联（NFC 碰一碰） | ❌ | 对端回 `6A82`，卡在平板侧应答 |
| OTA 升级 | ❌ | 移植包不接厂商升级通道 |

细节与每一项的根因见 [docs/05-known-issues.md](docs/05-known-issues.md)。

## 目前进度

| 阶段 | 内容 | 状态 |
|---|---|---|
| P1 能开机 | v4：海外 EX01 底座 + dash 原厂 vendor/odm | ✅ 已完成 |
| P2 通信底座 | v7–v9：机型身份、移动数据、电话 jar | ✅ 已完成 |
| P3 相机链路 | v10–v13：预览、拍照、录像、1080p/4K60 | ✅ 已完成 |
| P4 硬件读数 | v18–v21：vnet 模块、电池 SOH 真实值 | ✅ 已完成 |
| P5 OPPO 服务栈 | v22–v24：commcenterd + VINTF 放行 + service_contexts | ⚠️ HAL 通了，业务状态机未通 |
| P6 体验修补 | v25–v26：指纹录入、锁屏提示、相机驱逐、内置商店、SELinux 标签 | ✅ 已完成 |
| P7 互联闭环 | 一碰互联 / 通信共享端到端 | 🔄 未开始（缺对端配合） |
| P8 人脸解锁 | session 接口适配 | ⏸ 暂缓（指纹可用，优先级低） |

**整体：核心日用 ~85%，互联类 0/2。**

进度看板（含每个未完成项的具体卡点与下一步）见 [docs/08-progress.md](docs/08-progress.md)。

## 刷机前置条件

**缺一条就别刷**，尤其是回滚包。

- [ ] 机型确认：`dash` / `2602BRT18C` / MT6991，`ro.product.cpu.abilist=arm64-v8a`
- [ ] Bootloader **已解锁**：`fastboot getvar unlocked` → `yes`
- [ ] **回滚包已就位且校验过**（dash 原厂 super，约 10.28 GB），知道怎么刷回去
- [ ] 已刷过 `vbmeta_patched`（关闭校验）与 `vendor_boot_port.img`；没刷过就别只刷 super
- [ ] 有一份**已验证能开机**的基线镜像（v4 及以上），新补丁在它上面叠
- [ ] 数据已备份：只刷 super 不清 `userdata`，但首次动 vbmeta/vendor_boot、以及任何 `-w` 都会清
- [ ] PC 环境：Windows + PowerShell 7、Cervine Kitchen v0.3.0、`dump.erofs`、platform-tools、Python 3 + capstone
- [ ] 磁盘 ≥ 60 GB（一次迭代的中间产物：6.8 GB 系统镜像 ×2 + 11 GB super）
- [ ] 电量 > 50%，用可靠数据线，USB 调试已开、`adb root` 可用
- [ ] 接受一个现实：**fastbootd 起不来**，只能进 bootloader 直接刷 `super`（见 [docs/03-flash.md](docs/03-flash.md)）

完整清单与逐项校验命令：[docs/07-prerequisites.md](docs/07-prerequisites.md)。

## 快速开始

```powershell
# 1. 打二进制补丁（示例：相机扩展放行）
python scripts/patches/patch_libcsextimpl.py --src payload/libcsextimpl.so --dst payload/libcsextimpl_patch.so

# 2. 应用到源树（替换 + 可选内置应用 + 版本标记）
powershell -File scripts/build/apply_edits.ps1 -Root D:\PortingLab -Src <源树> -Payload payload -Tag mytag

# 3. 新增路径必须补 SELinux 标签，否则 unlabeled 会让应用启动即崩
powershell -File scripts/meta/add_labels.ps1 -Meta <meta 目录> -Item "my_stock/app/Foo|dir" -Item "my_stock/app/Foo/Foo.apk|644"

# 4. 打包（EROFS + super，约 13 分钟）
powershell -File scripts/build/build_super.ps1 -Root D:\PortingLab -Src <源树> -Meta <meta> -DashImages <dash原厂镜像> -Tag mytag
```

## 工具链

| 类别 | 工具 | 用途 |
|---|---|---|
| 打包 | **Cervine Kitchen v0.3.0**（`cervine-kitchen-cli`） | `fs pack-erofs` / `super pack` / `super inspect` |
| 镜像校验 | `dump.erofs`（erofs-utils） | 打包后校验 EROFS 超级块 |
| 反汇编 | **capstone** 5.x（Python） | 定位函数入口、验证 `bti c`、回读补丁 |
| APK 分析 | **androguard** 4.x | 核验包名、版本、权限、签名证书 |
| 设备交互 | **platform-tools**（adb / fastboot） | 刷机、`mount --bind` 热挂、logcat/dumpsys |
| 脚本 | PowerShell 7、Python 3 | 构建与补丁流程 |
| 日志 | adb logcat / dmesg / `dumpsys` | 全部结论都来自日志，不靠猜 |

## 参考与致谢

这个项目站在别人肩膀上，明确列出。

### 上游工程（本项目的起点）

- **wasp0001**（XDA）/ **cjosman**（GitHub）— **`warhol-coloros17-port`**（MIT）
  - 仓库：<https://github.com/cjosman/warhol-coloros17-port>
  - XDA 发布帖：*[ROM][17][warhol] ColorOS 17 Global (CPH2791_17.0.2.301) for Xiaomi 17T Pro — Full Daily Driver Port*
  - 上游把 OPPO Find X9 Pro 的 ColorOS 17 Global 移植到小米 17T Pro（`warhol` / MT6993）
  - **本项目使用的 system 源就是该项目发布的 `super_coloros_global_301.img`**
    （SHA-256 `801981d83384652d72be095394ffa2ab4c32301b4ea0d68912e0d06a42bd9043`）
  - 直接沿用的部分：
    - `super` 镜像结构认知与打包/检查思路（上游 `tools/super_packer`）
    - 安全刷机流程的骨架（上游 `scripts/`）
    - **相机驱逐问题的最初线索**：上游 `patches/camera/patch_cam6.py` 已经指出 `libcsextimpl.so` 里的
      `customIntelligentEviction` 会拆相机会话（他们按 Camera ID 6 处理）

> **重要且必须说清的一点**：本项目起点解包出来的 `libcsextimpl.so`（SHA-256 `3DEC0225…`）
> **本身就是上游已经打过 cam6 补丁的版本**，不是纯原厂文件。我们是在这个已修补的基线上，
> 把三处入口改成"恒放行"以适配 dash 的相机 id 布局（4 = 主摄，5/6 = mivi mock）。

### 工具与项目

- **Cervine Kitchen** —— EROFS 打包与 super 合成的整套 CLI，本项目的构建链完全建立在它之上
- **erofs-utils**（`dump.erofs`）—— 镜像结构校验
- **capstone** —— ARM64 反汇编引擎，所有"改哪里、改成什么"的判断都靠它
- **androguard** —— APK 静态分析
- **AOSP CameraService** —— 排除"资源冲突驱逐"时对照了 `handleEvictionsLocked` / `CameraState::getConflicting` / `clearStreamingRequest` 的实现
- **liblp / lpmake** —— super 分区元数据格式（经 CK 调用）

### 其他参考

- **dash 的开源设备树**（`android_device_xiaomi_dash`、`MewType-device_xiaomi_dash`，LineageOS 24.0 基线）
  —— 核对分区布局、`fstab.mt6991`、HAL 能力清单时参考
- **酷安社区**的移植与互联排障帖 —— 通信共享/一碰互联这条线的排查方向参考了社区帖子（[链接](https://www.coolapk.com/feed/75599307)）
- **ColorOS 的反汇编符号** —— `CameraServiceExtImpl_mtk.cpp` 这类源码路径并非来自泄露源码，而是从 `.so` 的符号名与字符串反推得到
- 各类 MTK 机型移植经验（`fastbootd` 与 `vbmeta` 组合、`super` 直刷、`my_stock` 布局）

**如果漏了你的工作**：开 issue 说一声，我补进这一节。

## 仓库结构

```
docs/            设备/分区/构建/刷机/前置条件/进度/每个补丁/已知问题/合规
docs/04-fixes/   8 篇补丁记录：相机、指纹、锁屏、通信共享、vnet、AudioParaManger、电池 SOH、SELinux
scripts/build/   参数化打包脚本（EROFS + super）
scripts/patches/ ARM64 二进制补丁（带原字节断言 + 回读校验）
scripts/meta/    SELinux 标签表增补
payload/         空目录：放你自己的补丁产物（.gitignore 已排除）
```

## 可复现性

补丁脚本不是"只能看"的。用仓库里的 `patch_libcsextimpl.py` 对原始 `libcsextimpl.so` 重打一遍：

```
新 md5: 6298d171ea2494577ec81d7c4e3761cb
```

与设备上正在跑的补丁版 **md5 完全一致**，三处偏移也都用真实 so 反汇编确认过入口是 `bti c`。

## 为什么值得看

- 相机"拍完就退回桌面"这种**没有任何日志**的问题，根因是 ColorOS 在 cameraserver 外挂的 `libcsextimpl.so` 里做了"同 App 开第二个相机就静默驱逐"，完整时序证据在 [camera 文档](docs/04-fixes/camera-eviction.md)
- 往 `my_stock/app` 塞应用后**启动即崩、报 `LoadedApk.getAssets()` 空指针**，真因是该路径不在 `system_file_contexts` 里、文件落到 `unlabeled`，system_server 打不开 APK —— 这类问题伪装成"应用自己的 bug"，很容易查错方向
- `fastbootd` 起不来时怎么刷 `super`（bootloader 把 super 当 raw 分区暴露）

## 贡献

- issue 用模板，**必须带**：现象、关键 logcat 片段、基线版本与补丁版本
- PR：一个补丁一个 commit，附"改前/改后"反汇编或哈希 + 验证方法 + 副作用
- **不要**在 PR 里带固件、厂商 APK、`super.img`

## 免责声明

仅供学习研究。刷机有变砖风险，自担。不得用于商业分发或绕过厂商授权。详见 [docs/06-legal.md](docs/06-legal.md)。

## License

脚本与文档：MIT。仓库不包含任何第三方专有代码或二进制。

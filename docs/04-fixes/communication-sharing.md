# 通信共享（网络 / 通话 / 短信）

状态：**部分可用**。HAL 能注册，但 UI 状态机仍会卡在"网络共享已断开，点恢复"。

## 已做到的部分

1. 从 warhol 的 super 里取出 OPPO 的 `commcenterd`（`vendor.oplus.hardware.communicationcenter` HAL）
2. 塞进 `system` 的对应位置，并把 `service_contexts` 里的服务名映射到 `hal_radio_service`
   （不映射的话 jar/so 拿到 `unlabeled` 标签，`link` 和 `dlopen` 都会被 SELinux 拒）
3. 修 `libbinder.so`：`Stability::requiresVintfDeclaration` 恒返回 false

第 3 步的原因：commcenterd 用 HAL 的 `aidl` 注册时，servicemanager 会做 VINTF 声明校验，我们的 `vendor` 是小米的、没有这条声明，于是被拒：

```
VINTF declaration error.  (分支 0xf020，返回 -3)
```

打法是入口处 `bti c ; mov w0,#0 ; ret`：

| 文件 | 偏移 | 字节 |
|---|---|---|
| `system/lib64/libbinder.so` | `0x883b0` | `5f2403d5 00008052 c0035fd6` |

脚本：[scripts/patches/patch_at_offset.py](../../scripts/patches/patch_at_offset.py)（通用版本，支持任意偏移写入 `bti c; mov w0,#N; ret`）

## 还卡在哪

- UI 侧（`com.oplus.communication` 相关服务）有一套私有状态机，点"恢复"会走一个握手；本机日志里握手在"对端能力查询"这一步之后就没了下文
- 平板侧是一加平板 2 Pro（原厂 ColorOS 17），按说能力齐全，但**平板保持只读**，没有验证是不是它那边没应答

## 下一步（给接手的人）

1. 把 `commcenterd` 与 UI 服务的日志级别打开（`persist.sys.assert.panic` / `log.tag.*`），抓"点恢复"那 30 秒的完整链路
2. 对照功能正常的一加手机，看状态机在第几步分叉
3. 检查 `vendor.oplus.hardware.communicationcenter` 的 `IFoo/default` 是否真的能 `getService` 到（`service list | grep communication`）
4. 如果确认卡在"NFC/蓝牙握手"，先把 [一碰互联](../05-known-issues.md) 的问题一起看，两者共用同一条通道

## 提示

`commcenterd_hal` 进程在 `ps -A` 里能看到，说明 HAL 本体是活的 —— 问题在状态机而不是加载。
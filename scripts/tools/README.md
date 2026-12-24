# 工具依赖

仓库里的脚本只做"操作流程 + 字节补丁"，不打包任何第三方工具。你需要自己准备：

| 工具 | 用途 | 备注 |
|---|---|---|
| **Cervine Kitchen v0.3.0** | `fs pack-erofs` / `super pack` / `super inspect` | 脚本默认路径 `D:\CervineKitchen\v0.3.0\...\cervine-kitchen-cli.exe`，用 `-Ck` 改 |
| `dump.erofs` | 打包后校验 EROFS 超级块 | 脚本默认 `D:\PortingLab\tools\erofs\bin\dump.erofs.exe` |
| platform-tools | `adb` / `fastboot` | 刷机与抓日志 |
| Python 3.9+ | 跑补丁脚本 | |
| `capstone` | ARM64 反汇编 | `pip install capstone` |

## 还需要你自己提供（仓库不含）

- 一份能开机的 `system` 源树（从你合法持有的固件里提取）
- dash 原厂 `vendor.img` / `odm.img` / `vendor_dlkm.img` / `odm_dlkm.img` / `system_dlkm.img`
- `vendor_boot_port.img` 与 `vbmeta_patched/vbmeta.img`（首次刷机用）
- 你要改的二进制（`libcsextimpl.so`、`libbinder.so`、`Settings.apk`、`SystemUI.apk` 等）

把它们放进 `payload/`（已在 `.gitignore` 里排除），再跑 `scripts/build/apply_edits.ps1`。

## 反汇编小抄

```bash
# 看某个偏移附近的指令
python -c "from capstone import *;import sys;d=open('x.so','rb').read();md=Cs(CS_ARCH_ARM64,CS_MODE_ARM);[print(hex(i.address),i.mnemonic,i.op_str) for i in md.disasm(d[0x883b0:0x883b0+32],0x883b0)]"

# 找符号（有符号表时）
readelf -sW x.so | grep -i eviction
```

常见 ARM64 片段：

```asm
5f2403d5   bti c
20008052   mov w0, #1
00008052   mov w0, #0
c0035fd6   ret
```
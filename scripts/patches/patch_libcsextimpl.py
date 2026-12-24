# 打 libcsextimpl.so 相机"智能驱逐"放行补丁
#
# 背景见 docs/04-fixes/camera-eviction.md
# 用法:
#   python patch_libcsextimpl.py --src path/to/libcsextimpl.so --dst path/to/libcsextimpl_patch.so
#   加 --dry-run 只打印反汇编，不写文件
import argparse
import hashlib
import sys

try:
    from capstone import Cs, CS_ARCH_ARM64, CS_MODE_ARM
except ImportError:
    print("需要 capstone:  pip install capstone", file=sys.stderr)
    sys.exit(2)

# 三处入口，偏移对 1,705,024 字节版 libcsextimpl.so 有效（ColorOS 17.0.2.301）
TARGETS = [
    (0x115900, "CameraServiceExtImpl_mtk::customIntelligentEviction"),
    (0x08C8D0, "CameraServiceExtImpl::customIntelligentEviction"),
    (0x079C40, "CameraServiceExtImpl::customSaveIntelligentEviction"),
]

BTI_C = bytes.fromhex("5f2403d5")
# bti c ; mov w0,#1 ; ret     返回值 true = 放行
PATCH = bytes.fromhex("5f2403d5" "20008052" "c0035fd6")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", required=True)
    ap.add_argument("--dst", required=True)
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()

    raw = bytearray(open(args.src, "rb").read())
    print(f"输入: {args.src}  ({len(raw)} 字节)")
    print(f"原 md5: {hashlib.md5(raw).hexdigest()}")

    md = Cs(CS_ARCH_ARM64, CS_MODE_ARM)

    for va, name in TARGETS:
        cur = bytes(raw[va:va + 4])
        print(f"\n--- {name} @ {va:#x}")
        for i in md.disasm(bytes(raw[va:va + 16]), va):
            print(f"    {i.address:#x}: {i.mnemonic}\t{i.op_str}")
        if cur != BTI_C:
            print(f"!! 入口不是 bti c（实际 {cur.hex()}），版本不匹配，已停止", file=sys.stderr)
            return 1
        if args.dry_run:
            print("    (dry-run，未写入)")
            continue
        raw[va:va + 12] = PATCH
        print(f"    写入: bti c ; mov w0,#1 ; ret")

    if args.dry_run:
        print("\ndry-run 完成，未生成文件")
        return 0

    open(args.dst, "wb").write(raw)
    print(f"\n输出: {args.dst}")
    print(f"新 md5: {hashlib.md5(bytes(raw)).hexdigest()}")

    # 回读校验
    chk = open(args.dst, "rb").read()
    for va, name in TARGETS:
        got = chk[va:va + 12]
        ok = "OK" if got == PATCH else "FAIL"
        print(f"  回读 [{ok}] {name} @ {va:#x}: {got.hex()}")
        if got != PATCH:
            return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
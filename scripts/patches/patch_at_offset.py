# 通用 ARM64 "恒返回常量" 补丁器
#
# 用途：把一个函数的入口改成 bti c ; mov w0,#N ; ret，用于"让某个布尔判定恒真/恒假"。
# 已在 libbinder.so 的 Stability::requiresVintfDeclaration 上验证（恒 false）。
#
# 用法:
#   python patch_at_offset.py --src in.so --dst out.so --offset 0x883b0 --ret 0
#   python patch_at_offset.py --src in.so --dst out.so --offset 0x883b0 --ret 0 --dry-run
#
# 注意：
#   - 只适合"函数入口就是 bti c、且无 callee-saved 寄存器需要恢复"的简单判定函数
#   - 写入前会断言入口字节为 bti c，写后回读反汇编；任一不符即失败退出
import argparse
import hashlib
import sys

try:
    from capstone import Cs, CS_ARCH_ARM64, CS_MODE_ARM
except ImportError:
    print("需要 capstone:  pip install capstone", file=sys.stderr)
    sys.exit(2)

BTI_C = bytes.fromhex("5f2403d5")


def build_patch(ret_value: int) -> bytes:
    if not 0 <= ret_value <= 0xFFFF:
        raise ValueError("ret 必须在 0..65535")
    # mov w0, #imm  ->  0x52800000 | (imm16 << 5)
    mov = (0x52800000 | ((ret_value & 0xFFFF) << 5)).to_bytes(4, "little")
    return BTI_C + mov + bytes.fromhex("c0035fd6")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", required=True)
    ap.add_argument("--dst", required=True)
    ap.add_argument("--offset", required=True, type=lambda x: int(x, 0))
    ap.add_argument("--ret", type=int, default=0, help="返回值，0 或 1（默认 0）")
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()

    patch = build_patch(args.ret)
    raw = bytearray(open(args.src, "rb").read())
    va = args.offset

    print(f"输入: {args.src}  ({len(raw)} 字节)  md5={hashlib.md5(raw).hexdigest()}")
    print(f"偏移: {va:#x}   写入: bti c ; mov w0,#{args.ret} ; ret   -> {patch.hex()}")

    md = Cs(CS_ARCH_ARM64, CS_MODE_ARM)
    print("改前:")
    for i in md.disasm(bytes(raw[va:va + 16]), va):
        print(f"    {i.address:#x}: {i.mnemonic}\t{i.op_str}")

    if bytes(raw[va:va + 4]) != BTI_C:
        print(f"!! 入口不是 bti c（实际 {bytes(raw[va:va+4]).hex()}），停止", file=sys.stderr)
        return 1

    if args.dry_run:
        print("dry-run，未写入")
        return 0

    raw[va:va + 12] = patch
    open(args.dst, "wb").write(raw)

    chk = open(args.dst, "rb").read()
    got = chk[va:va + 12]
    print("改后:")
    for i in md.disasm(got, va):
        print(f"    {i.address:#x}: {i.mnemonic}\t{i.op_str}")
    if got != patch:
        print("!! 回读不一致，补丁失败", file=sys.stderr)
        return 1
    print(f"输出: {args.dst}  md5={hashlib.md5(chk).hexdigest()}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
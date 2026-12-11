"""Fast screen capture: boots the image, types GUI, waits for the frame to be
drawn, then dumps text and graphic screens as PNG."""

import os
import struct
import sys
import zlib

from unicorn import Uc, UC_ARCH_X86, UC_MODE_16, UC_HOOK_INTR, UC_HOOK_INSN
from unicorn.x86_const import (
    UC_X86_REG_CS, UC_X86_REG_IP, UC_X86_REG_ES, UC_X86_REG_BX, UC_X86_REG_AX,
    UC_X86_REG_CX, UC_X86_REG_DX, UC_X86_REG_EFLAGS, UC_X86_INS_IN, UC_X86_INS_OUT,
)

HERE = os.path.dirname(os.path.abspath(__file__))
IMG = os.path.join(HERE, "out", "M8086.IMG")
OUT = os.path.join(HERE, "out")


def png_gray1(path, width, height, getpix):
    raw = bytearray()
    for y in range(height):
        raw.append(0)
        byte = 0
        bits = 0
        for x in range(width):
            byte = (byte << 1) | (1 if getpix(x, y) else 0)
            bits += 1
            if bits == 8:
                raw.append(byte)
                byte = 0
                bits = 0
        if bits:
            raw.append(byte << (8 - bits))

    def chunk(tag, data):
        return (struct.pack(">I", len(data)) + tag + data
                + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF))

    ihdr = struct.pack(">IIBBBBB", width, height, 1, 0, 0, 0, 0)
    blob = (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr)
            + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b""))
    open(path, "wb").write(blob)


def main():
    img = open(IMG, "rb").read()
    uc = Uc(UC_ARCH_X86, UC_MODE_16)
    uc.mem_map(0, 0x100000, 7)
    uc.mem_write(0x7C00, img[:512])
    uc.reg_write(UC_X86_REG_CS, 0)
    uc.reg_write(UC_X86_REG_IP, 0x7C00)

    st = {"mode": 3, "keys": [], "bios": []}

    def on_intr(uc, intno, user):
        if intno == 0x13:
            ax = uc.reg_read(UC_X86_REG_AX)
            ah = (ax >> 8) & 0xFF
            if ah == 0:
                uc.reg_write(UC_X86_REG_EFLAGS, uc.reg_read(UC_X86_REG_EFLAGS) & ~1)
                return
            if ah == 2:
                al = ax & 0xFF
                cx = uc.reg_read(UC_X86_REG_CX)
                dx = uc.reg_read(UC_X86_REG_DX)
                es = uc.reg_read(UC_X86_REG_ES)
                bx = uc.reg_read(UC_X86_REG_BX)
                lba = ((cx >> 8) & 0xFF) * 36 + ((dx >> 8) & 0xFF) * 18 + (cx & 0x3F) - 1
                uc.mem_write((es << 4) + bx, img[lba * 512:lba * 512 + al * 512])
                uc.reg_write(UC_X86_REG_AX, ax & 0xFF00)
                uc.reg_write(UC_X86_REG_EFLAGS, uc.reg_read(UC_X86_REG_EFLAGS) & ~1)
                return
            raise RuntimeError("int13 ah=%02X" % ah)
        if intno == 0x10:
            ax = uc.reg_read(UC_X86_REG_AX)
            if ((ax >> 8) & 0xFF) == 0:
                st["mode"] = ax & 0xFF
            elif ((ax >> 8) & 0xFF) == 0x0E:
                st["bios"].append(chr(ax & 0xFF))
            return
        if intno == 0x16:
            return
        raise RuntimeError("int %02X" % intno)

    def on_in(uc, port, size, user):
        value = 0
        if port == 0x64:
            value = 1 if st["keys"] else 0
        elif port == 0x60 and st["keys"]:
            value = st["keys"].pop(0)
        return value & 0xFF

    uc.hook_add(UC_HOOK_INTR, on_intr)
    uc.hook_add(UC_HOOK_INSN, on_in, None, 1, 0, UC_X86_INS_IN)
    uc.hook_add(UC_HOOK_INSN, lambda uc, p, s, v, u: None, None, 1, 0, UC_X86_INS_OUT)

    def run(steps):
        start = (uc.reg_read(UC_X86_REG_CS) << 4) | uc.reg_read(UC_X86_REG_IP)
        uc.emu_start(start, 0, count=steps)

    run(400_000)
    text = uc.mem_read(0xB8000, 80 * 25 * 2)
    rows = ["".join(chr(text[(r * 80 + c) * 2]) for c in range(80)).rstrip()
            for r in range(25)]
    print("--- text screen ---")
    print("\n".join(rows).rstrip())

    st["keys"].extend([0x22, 0x16, 0x17, 0x1C])

    for _ in range(60):
        run(1_000_000)
        if st["mode"] == 0x11:
            break
    print("mode: 0x%02X" % st["mode"])
    if st["mode"] != 0x11:
        return 1

    def pixel(x, y):
        return uc.mem_read(0xA0000 + y * 80 + (x >> 3), 1)[0] >> (7 - (x & 7)) & 1

    import build
    _, table = build.build_kernel()
    loop = 0x8000 + table["gui_loop"]
    start = (uc.reg_read(UC_X86_REG_CS) << 4) | uc.reg_read(UC_X86_REG_IP)
    uc.emu_start(start, loop, count=80_000_000)
    print("drawing finished at gui_loop=0x%04X" % loop)

    fb = uc.mem_read(0xA0000, 80 * 480)
    png_gray1(os.path.join(OUT, "screen.png"), 640, 480,
              lambda x, y: (fb[y * 80 + (x >> 3)] >> (7 - (x & 7))) & 1)
    print("screenshot:", os.path.join(OUT, "screen.png"))
    return 0


if __name__ == "__main__":
    sys.exit(main())

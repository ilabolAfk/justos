"""Checks keyboard and PS/2 mouse handling end to end in Unicorn."""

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
sys.path.insert(0, HERE)
import build  # noqa: E402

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

    st = {"mode": 3, "kbd": [], "aux": [], "bios": []}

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
            ah = (ax >> 8) & 0xFF
            if ah == 0:
                st["mode"] = ax & 0xFF
            elif ah == 0x0E:
                st["bios"].append(chr(ax & 0xFF))
            return
        if intno == 0x16:
            return
        raise RuntimeError("int %02X" % intno)

    def on_in(uc, port, size, user):
        value = 0
        if port == 0x64:
            if st["kbd"]:
                value = 1
            elif st["aux"]:
                value = 0x21
        elif port == 0x60:
            if st["kbd"]:
                value = st["kbd"].pop(0)
            elif st["aux"]:
                value = st["aux"].pop(0)
        if size == 1:
            uc.reg_write(UC_X86_REG_AX,
                         (uc.reg_read(UC_X86_REG_AX) & 0xFF00) | (value & 0xFF))
        else:
            uc.reg_write(UC_X86_REG_AX, value & 0xFFFF)

    uc.hook_add(UC_HOOK_INTR, on_intr)
    uc.hook_add(UC_HOOK_INSN, on_in, None, 1, 0, UC_X86_INS_IN)
    uc.hook_add(UC_HOOK_INSN, lambda uc, p, s, v, u: None, None, 1, 0, UC_X86_INS_OUT)

    def run(steps):
        start = (uc.reg_read(UC_X86_REG_CS) << 4) | uc.reg_read(UC_X86_REG_IP)
        uc.emu_start(start, 0, count=steps)

    def screen_text():
        data = uc.mem_read(0xB8000, 80 * 25 * 2)
        return "".join(chr(data[(r * 80 + c) * 2]) for r in range(25) for c in range(80))

    def var(name):
        _, table = build.build_kernel()
        return uc.mem_read(0x8000 + table[name], 2)

    run(300_000)
    print("banner ok:", "JUSTOS 0.2" in screen_text())

    st["kbd"].extend([0x2F, 0x12, 0x13, 0x1C])
    run(300_000)
    print("VER ok:", "16-BIT REAL MODE" in screen_text())

    st["kbd"].extend([0x22, 0x16, 0x17, 0x1C])
    for _ in range(20):
        run(100_000)
        if st["mode"] == 0x11:
            break
    print("GUI mode:", hex(st["mode"]))
    if st["mode"] != 0x11:
        return 1

    _, table = build.build_kernel()
    loop = 0x8000 + table["gui_loop"]
    start = (uc.reg_read(UC_X86_REG_CS) << 4) | uc.reg_read(UC_X86_REG_IP)
    uc.emu_start(start, loop, count=80_000_000)

    fb = uc.mem_read(0xA0000, 80 * 480)
    png_gray1(os.path.join(OUT, "screen.png"), 640, 480,
              lambda x, y: (fb[y * 80 + (x >> 3)] >> (7 - (x & 7))) & 1)
    print("screen.png written")

    pos = var("cx_pos")
    x0 = int.from_bytes(pos, "little")
    print("cursor x before:", x0)

    st["aux"].extend([0x08, 0x28, 0x00])
    run(200_000)
    x1 = int.from_bytes(var("cx_pos"), "little")
    print("cursor x after move:", x1, "changed:", x1 != x0)

    st["kbd"].append(0x01)
    run(300_000)
    print("mode after ESC:", hex(st["mode"]))
    return 0


if __name__ == "__main__":
    sys.exit(main())

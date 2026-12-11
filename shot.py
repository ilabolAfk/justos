import os
import struct
import sys
import zlib

from unicorn import Uc, UC_ARCH_X86, UC_MODE_16, UC_HOOK_INTR, UC_HOOK_INSN
from unicorn.x86_const import *

HERE = os.path.dirname(os.path.abspath(__file__))
IMG = os.path.join(HERE, "out", "M8086.IMG")
img = open(IMG, "rb").read()

uc = Uc(UC_ARCH_X86, UC_MODE_16)
uc.mem_map(0, 0x100000, 7)
uc.mem_write(0x7C00, img[:512])
uc.reg_write(UC_X86_REG_CS, 0)
uc.reg_write(UC_X86_REG_IP, 0x7C00)
st = {"kbd": [], "aux": [], "mode": 3}


def on_intr(uc, intno, user):
    if intno == 0x13:
        ax = uc.reg_read(UC_X86_REG_AX)
        ah = (ax >> 8) & 0xFF
        if ah == 0:
            uc.reg_write(UC_X86_REG_EFLAGS, uc.reg_read(UC_X86_REG_EFLAGS) & ~1)
            return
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
    if intno == 0x10:
        ax = uc.reg_read(UC_X86_REG_AX)
        if ((ax >> 8) & 0xFF) == 0:
            st["mode"] = ax & 0xFF
        return
    if intno == 0x16:
        return
    if intno == 0x60:
        off = int.from_bytes(uc.mem_read(0x180, 2), "little")
        seg = int.from_bytes(uc.mem_read(0x182, 2), "little")
        sp = uc.reg_read(UC_X86_REG_SP)
        for value in (uc.reg_read(UC_X86_REG_EFLAGS), uc.reg_read(UC_X86_REG_CS),
                      uc.reg_read(UC_X86_REG_IP)):
            sp -= 2
            uc.mem_write(sp, value.to_bytes(2, "little"))
        uc.reg_write(UC_X86_REG_SP, sp)
        uc.reg_write(UC_X86_REG_CS, seg)
        uc.reg_write(UC_X86_REG_IP, off)
        return
    raise RuntimeError("int %02X" % intno)


def on_in(uc, port, size, user):
    v = 0
    if port == 0x64:
        v = 1 if st["kbd"] else (0x21 if st["aux"] else 0)
    elif port == 0x60:
        if st["kbd"]:
            v = st["kbd"].pop(0)
        elif st["aux"]:
            v = st["aux"].pop(0)
    return v & 0xFF


uc.hook_add(UC_HOOK_INTR, on_intr)
uc.hook_add(UC_HOOK_INSN, on_in, None, 1, 0, UC_X86_INS_IN)
uc.hook_add(UC_HOOK_INSN, lambda uc, p, s, v, u: None, None, 1, 0, UC_X86_INS_OUT)


def run(n):
    start = (uc.reg_read(UC_X86_REG_CS) << 4) | uc.reg_read(UC_X86_REG_IP)
    uc.emu_start(start, 0, count=n)


def png(path, fb):
    raw = bytearray()
    for y in range(480):
        raw.append(0)
        row = fb[y * 80:(y + 1) * 80]
        raw.extend(row)

    def chunk(tag, data):
        return (struct.pack(">I", len(data)) + tag + data
                + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF))

    ihdr = struct.pack(">IIBBBBB", 640, 480, 1, 0, 0, 0, 0)
    blob = (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr)
            + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b""))
    open(path, "wb").write(blob)


run(300_000)
st["kbd"].extend([0x22, 0x16, 0x17, 0x1C])
for _ in range(40):
    run(100_000)
    if st["mode"] == 0x11:
        break
run(40_000_000)
png(os.path.join(HERE, "out", "screen.png"), uc.mem_read(0xA0000, 80 * 480))
print("saved")

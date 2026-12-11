"""GUI crash test: random mouse traffic, clicks, drags, keys."""

import os
import random
import sys

from unicorn import Uc, UC_ARCH_X86, UC_MODE_16, UC_HOOK_INTR, UC_HOOK_INSN
from unicorn.x86_const import *

HERE = os.path.dirname(os.path.abspath(__file__))
IMG = os.path.join(HERE, "out", "M8086.IMG")


def main():
    img = open(IMG, "rb").read()
    uc = Uc(UC_ARCH_X86, UC_MODE_16)
    uc.mem_map(0, 0x100000, 7)
    uc.mem_write(0x7C00, img[:512])
    uc.reg_write(UC_X86_REG_CS, 0)
    uc.reg_write(UC_X86_REG_IP, 0x7C00)

    st = {"kbd": [], "aux": [], "mode": 3, "ints": 0}

    def on_intr(uc, intno, user):
        st["ints"] += 1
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
                data = img[lba * 512:lba * 512 + al * 512]
                if len(data) < al * 512:
                    raise RuntimeError("disk read past end")
                uc.mem_write((es << 4) + bx, data)
                uc.reg_write(UC_X86_REG_AX, ax & 0xFF00)
                uc.reg_write(UC_X86_REG_EFLAGS, uc.reg_read(UC_X86_REG_EFLAGS) & ~1)
                return
            raise RuntimeError("int13 ah=%02X" % ah)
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
            if st["kbd"]:
                v = 1
            elif st["aux"]:
                v = 0x21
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

    rnd = random.Random(20251211)

    run(300_000)
    st["kbd"].extend([0x22, 0x16, 0x17, 0x1C])
    for _ in range(40):
        run(100_000)
        if st["mode"] == 0x11:
            break
    print("gui:", hex(st["mode"]))
    if st["mode"] != 0x11:
        return 1
    run(40_000_000)

    def packet(dx, dy, btn):
        b0 = 0x08 | (btn & 7)
        if dx < 0:
            b0 |= 0x10
            dx += 256
        if dy < 0:
            b0 |= 0x20
            dy += 256
        st["aux"].extend([b0, dx & 0xFF, dy & 0xFF])

    clicks = 0
    drags = 0
    for step in range(400):
        packet(rnd.randint(-30, 30), rnd.randint(-30, 30), 0)
        run(20_000)
        if step % 5 == 0:
            packet(0, 0, 1)
            clicks += 1
            run(20_000)
            for _ in range(3):
                packet(rnd.randint(-15, 15), rnd.randint(-15, 15), 1)
                run(20_000)
            packet(0, 0, 0)
            drags += 1
            run(20_000)
        if st["mode"] != 0x11:
            print("left gui at step", step, "mode", hex(st["mode"]))
            break

    print("clicks:", clicks, "gestures:", drags, "ints:", st["ints"])
    print("mode:", hex(st["mode"]))
    if st["mode"] == 0x11:
        st["kbd"].append(0x01)
        run(30_000_000)
        print("after esc:", hex(st["mode"]))
    return 0


if __name__ == "__main__":
    sys.exit(main())

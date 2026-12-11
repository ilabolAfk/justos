"""Shell crash test: junk scancodes, long input, repeated commands."""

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

    st = {"kbd": [], "mode": 3}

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
        return st["kbd"].pop(0) if (port == 0x60 and st["kbd"]) else (1 if port == 0x64 and st["kbd"] else 0)

    uc.hook_add(UC_HOOK_INTR, on_intr)
    uc.hook_add(UC_HOOK_INSN, on_in, None, 1, 0, UC_X86_INS_IN)
    uc.hook_add(UC_HOOK_INSN, lambda uc, p, s, v, u: None, None, 1, 0, UC_X86_INS_OUT)

    def run(n):
        start = (uc.reg_read(UC_X86_REG_CS) << 4) | uc.reg_read(UC_X86_REG_IP)
        uc.emu_start(start, 0, count=n)

    rnd = random.Random(777)
    run(300_000)

    for round_ in range(30):
        seq = []
        for _ in range(40):
            r = rnd.random()
            if r < 0.1:
                seq.extend([0xE0, rnd.randint(0x47, 0x53)])
            elif r < 0.2:
                seq.append(rnd.randint(0x3B, 0x44))
            else:
                seq.append(rnd.randint(0x02, 0x39))
        seq.extend([0x2F, 0x12, 0x13, 0x1C])  # VER + Enter
        st["kbd"].extend(seq)
        run(400_000)

    st["kbd"].extend([0x2F, 0x12, 0x13, 0x1C])
    run(600_000)

    data = uc.mem_read(0xB8000, 80 * 25 * 2)
    text = "".join(chr(data[i]) for i in range(0, len(data), 2))
    print("alive, mode:", hex(st["mode"]))
    print("VER answered:", "16-BIT" in text)
    rows = [text[r * 80:(r + 1) * 80].rstrip() for r in range(25)]
    for r in rows:
        if r:
            print("|%s|" % r)
    return 0


if __name__ == "__main__":
    sys.exit(main())

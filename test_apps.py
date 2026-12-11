"""Boots the image, lists apps, launches EDIT and SNAKE."""

import os
import sys

from unicorn import Uc, UC_ARCH_X86, UC_MODE_16, UC_HOOK_INTR, UC_HOOK_INSN
from unicorn.x86_const import (
    UC_X86_REG_CS, UC_X86_REG_IP, UC_X86_REG_ES, UC_X86_REG_BX, UC_X86_REG_AX,
    UC_X86_REG_CX, UC_X86_REG_DX, UC_X86_REG_EFLAGS, UC_X86_REG_SP, UC_X86_INS_IN, UC_X86_INS_OUT,
)

HERE = os.path.dirname(os.path.abspath(__file__))
IMG = os.path.join(HERE, "out", "M8086.IMG")

KEYS = {"A": 0x1E, "P": 0x19, "S": 0x1F, "R": 0x13, "U": 0x16, "N": 0x31,
        "E": 0x12, "D": 0x20, "I": 0x17, "T": 0x14, "K": 0x25, "G": 0x22,
        " ": 0x39, "ENTER": 0x1C, "ESC": 0x01}


def main():
    img = open(IMG, "rb").read()
    uc = Uc(UC_ARCH_X86, UC_MODE_16)
    uc.mem_map(0, 0x100000, 7)
    uc.mem_write(0x7C00, img[:512])
    uc.reg_write(UC_X86_REG_CS, 0)
    uc.reg_write(UC_X86_REG_IP, 0x7C00)

    st = {"keys": [], "mode": 3}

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
                data = img[lba * 512:lba * 512 + al * 512]
                if len(data) < al * 512:
                    raise RuntimeError("read past image")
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
            for value in (uc.reg_read(UC_X86_REG_EFLAGS),
                          uc.reg_read(UC_X86_REG_CS),
                          uc.reg_read(UC_X86_REG_IP)):
                sp -= 2
                uc.mem_write(sp, value.to_bytes(2, "little"))
            uc.reg_write(UC_X86_REG_SP, sp)
            uc.reg_write(UC_X86_REG_CS, seg)
            uc.reg_write(UC_X86_REG_IP, off)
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

    def screen():
        data = uc.mem_read(0xB8000, 80 * 25 * 2)
        rows = ["".join(chr(data[(r * 80 + c) * 2]) for c in range(80)).rstrip()
                for r in range(25)]
        return "\n".join(rows)

    def typ(text):
        if text in ("ENTER", "ESC"):
            st["keys"].append(KEYS[text])
        else:
            for ch in text:
                st["keys"].append(KEYS[ch])
        run(400_000)

    run(300_000)
    typ("APPS")
    typ("ENTER")
    print("--- APPS ---")
    print(screen().split("JUSTOS>")[-1].strip()[:300])

    typ("RUN EDIT")
    typ("ENTER")
    run(400_000)
    print("--- EDIT ---")
    print(screen()[:900])

    st["keys"].append(KEYS["ESC"])
    run(400_000)

    typ("RUN SNAKE")
    typ("ENTER")
    run(1_500_000)
    print("--- SNAKE ---")
    print(screen()[:600])
    return 0


if __name__ == "__main__":
    sys.exit(main())

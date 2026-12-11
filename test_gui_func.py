"""Functional GUI test: drag, menus, launcher, Esc."""

import os
import struct
import sys

from unicorn import Uc, UC_ARCH_X86, UC_MODE_16, UC_HOOK_INTR, UC_HOOK_INSN
from unicorn.x86_const import *

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build  # noqa: E402

IMG = os.path.join(HERE, "out", "M8086.IMG")


def main():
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
            if st["kbd"]:
                v = 1
            elif st["aux"]:
                v = 0x21
        elif port == 0x60:
            if st["kbd"]:
                v = st["kbd"].pop(0)
            elif st["aux"]:
                v = st["aux"].pop(0)
                st["pops"] = st.get("pops", 0) + 1
        return v & 0xFF

    uc.hook_add(UC_HOOK_INTR, on_intr)
    uc.hook_add(UC_HOOK_INSN, on_in, None, 1, 0, UC_X86_INS_IN)
    uc.hook_add(UC_HOOK_INSN, lambda uc, p, s, v, u: None, None, 1, 0, UC_X86_INS_OUT)

    import json
    raw = json.load(open(os.path.join(HERE, "out", "labels.json")))
    table = {k: v - 0x8000 for k, v in raw.items()}

    def run(n):
        start = (uc.reg_read(UC_X86_REG_CS) << 4) | uc.reg_read(UC_X86_REG_IP)
        uc.emu_start(start, 0, count=n)

    def var(name):
        return int.from_bytes(uc.mem_read(0x8000 + table[name], 2), "little")

    def byte(name):
        return uc.mem_read(0x8000 + table[name], 1)[0]

    def setvar(name, value):
        uc.mem_write(0x8000 + table[name], struct.pack("<H", value))

    def packet(dx, dy, btn):
        b0 = 0x08 | (btn & 7)
        if dx < 0:
            b0 |= 0x10
            dx += 256
        if dy < 0:
            b0 |= 0x20
            dy += 256
        st["aux"].extend([b0, dx & 0xFF, dy & 0xFF])
        run(120_000)

    run(300_000)
    st["kbd"].extend([0x22, 0x16, 0x17, 0x1C])
    for _ in range(40):
        run(100_000)
        if st["mode"] == 0x11:
            break
    print("gui:", hex(st["mode"]))
    run(40_000_000)

    setvar("cx_pos", 200)
    setvar("cy_pos", 70)
    run(200_000)
    print("before press: mprev=%d mflags=%d" % (byte("mprev"), byte("mflags")))
    packet(0, 0, 1)
    run(400_000)
    print("pops=%d press: mprev=%d mstate=%d cx=%d cy=%d drag=%d" %
          (st.get("pops", 0), byte("mprev"), byte("mstate"),
           var("cx_pos"), var("cy_pos"), byte("dragging")))
    for _ in range(6):
        packet(8, 5, 1)
    packet(0, 0, 0)
    run(30_000_000)
    print("after drag: wdx=%d wdy=%d dragging=%d" % (var("wdx"), var("wdy"), byte("dragging")))

    setvar("cx_pos", 110)
    setvar("cy_pos", 10)
    packet(0, 0, 1)
    packet(0, 0, 0)
    run(2_000_000)
    print("menu open:", byte("menu_open"))

    setvar("cx_pos", 600)
    setvar("cy_pos", 400)
    packet(0, 0, 1)
    packet(0, 0, 0)
    run(30_000_000)
    print("menu closed:", byte("menu_open") == 0)

    st["kbd"].append(0x01)
    run(2_000_000)
    print("after esc mode:", hex(st["mode"]))
    return 0


if __name__ == "__main__":
    sys.exit(main())

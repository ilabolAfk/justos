"""Unit checks for input handling: ESC, mouse move, click targets."""

import os
import struct
import sys

from unicorn import Uc, UC_ARCH_X86, UC_MODE_16, UC_HOOK_INSN, UC_HOOK_INTR
from unicorn.x86_const import UC_X86_REG_CS, UC_X86_REG_IP, UC_X86_REG_SP, UC_X86_INS_IN, UC_X86_INS_OUT

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build  # noqa: E402

ORG = 0x8000


def main():
    kernel, table = build.build_kernel()
    uc = Uc(UC_ARCH_X86, UC_MODE_16)
    uc.mem_map(0, 0x100000, 7)
    uc.mem_write(ORG, kernel)

    st = {"kbd": [], "aux": []}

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
        return value & 0xFF

    uc.hook_add(UC_HOOK_INSN, on_in, None, 1, 0, UC_X86_INS_IN)
    uc.hook_add(UC_HOOK_INSN, lambda uc, p, s, v, u: None, None, 1, 0, UC_X86_INS_OUT)
    uc.hook_add(UC_HOOK_INTR, lambda uc, n, u: None)

    def call(addr, steps=40000):
        uc.mem_write(0x7E00, b"\xEB\xFE")
        uc.mem_write(0x7F00, struct.pack("<H", 0x7E00))
        uc.reg_write(UC_X86_REG_SP, 0x7F00)
        uc.reg_write(UC_X86_REG_CS, 0)
        uc.reg_write(UC_X86_REG_IP, addr)
        uc.emu_start(addr, 0, count=steps)

    def poll():
        call(ORG + table["input_poll"])

    def w16(name, value):
        uc.mem_write(ORG + table[name], struct.pack("<H", value))

    def r16(name):
        return int.from_bytes(uc.mem_read(ORG + table[name], 2), "little")

    def rb(name):
        return uc.mem_read(ORG + table[name], 1)[0]

    def packet(data):
        st["aux"].extend(data)
        for _ in range(3):
            poll()

    def click(x, y):
        w16("cx_pos", x)
        w16("cy_pos", y)
        packet([0x08, 0, 0])
        packet([0x09, 0, 0])

    rb("gui_exit")
    st["kbd"].append(0x01)
    poll()
    print("ESC:", rb("gui_exit") == 1)
    uc.mem_write(ORG + table["gui_exit"], b"\x00")

    w16("cx_pos", 320)
    w16("cy_pos", 240)
    packet([0x08, 0x28, 0x00])
    print("move:", r16("cx_pos") == 360)

    uc.mem_write(ORG + table["menu_open"], b"\x00")
    uc.mem_write(ORG + table["mprev"], b"\x00")
    click(110, 10)
    print("FILE menu open:", rb("menu_open") == 1, "at x", r16("menu_x"))

    uc.mem_write(ORG + table["dialog_open"], b"\x00")
    uc.mem_write(ORG + table["mprev"], b"\x00")
    click(110, 30)
    print("ABOUT dialog:", rb("dialog_open") == 1, "menu closed:", rb("menu_open") == 0)

    uc.mem_write(ORG + table["mprev"], b"\x00")
    click(400, 400)
    print("dialog closed:", rb("dialog_open") == 0)

    uc.mem_write(ORG + table["mprev"], b"\x00")
    click(80, 120)
    print("folder click survived")
    return 0


if __name__ == "__main__":
    sys.exit(main())

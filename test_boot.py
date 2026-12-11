"""Runtime test: executes the 8086 boot sector of out/M8086.IMG in Unicorn.

Requires: pip install unicorn
Run:      python test_boot.py
"""

import os
import sys

from unicorn import Uc, UC_ARCH_X86, UC_MODE_16, UC_HOOK_INTR
from unicorn.x86_const import (
    UC_X86_REG_CS, UC_X86_REG_IP, UC_X86_REG_AH, UC_X86_REG_AL,
)

HERE = os.path.dirname(os.path.abspath(__file__))
IMG = os.path.join(HERE, "out", "M8086.IMG")
EXPECTED = "JustOS 8086\r\n"


def main():
    if not os.path.exists(IMG):
        print("missing", IMG, "- run build.py first")
        return 1

    sector = open(IMG, "rb").read()[:512]
    if sector[510:512] != b"\x55\xAA":
        print("FAIL: no boot signature")
        return 1

    uc = Uc(UC_ARCH_X86, UC_MODE_16)
    uc.mem_map(0, 0x20000, 7)
    uc.mem_write(0x7C00, sector)
    uc.reg_write(UC_X86_REG_CS, 0)
    uc.reg_write(UC_X86_REG_IP, 0x7C00)

    out = []

    def on_intr(uc, intno, user):
        if intno != 0x10:
            raise RuntimeError("unexpected int %02X" % intno)
        if uc.reg_read(UC_X86_REG_AH) == 0x0E:
            out.append(chr(uc.reg_read(UC_X86_REG_AL)))

    uc.hook_add(UC_HOOK_INTR, on_intr)
    uc.emu_start(0x7C00, 0, count=200000)

    text = "".join(out)
    print(text.replace("\r\n", "\n"))
    if not text.startswith(EXPECTED):
        print("FAIL: banner mismatch")
        return 1
    if "GUI build pending" not in text:
        print("FAIL: message truncated")
        return 1
    print("OK: boot sector prints the banner and halts")
    return 0


if __name__ == "__main__":
    sys.exit(main())

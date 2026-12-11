import struct
import sys

sys.path.insert(0, r"justos")
import build
from unicorn import Uc, UC_ARCH_X86, UC_MODE_16, UC_HOOK_INTR
from unicorn.x86_const import *

kernel, table = build.build_kernel()
uc = Uc(UC_ARCH_X86, UC_MODE_16)
uc.mem_map(0, 0x100000, 7)
uc.mem_write(0x8000, kernel)
uc.hook_add(UC_HOOK_INTR, lambda uc, n, u: None)


def call(name, steps=200000):
    addr = 0x8000 + table[name]
    uc.mem_write(0x7E00, b"\xEB\xFE")
    uc.mem_write(0x7F00, struct.pack("<H", 0x7E00))
    uc.reg_write(UC_X86_REG_SP, 0x7F00)
    uc.reg_write(UC_X86_REG_CS, 0)
    uc.reg_write(UC_X86_REG_IP, addr)
    uc.emu_start(addr, 0, count=steps)


def w16(n, v):
    uc.mem_write(0x8000 + table[n], struct.pack("<H", v))


def wb(n, v):
    uc.mem_write(0x8000 + table[n], bytes([v]))


uc.reg_write(UC_X86_REG_DS, 0)
uc.reg_write(UC_X86_REG_ES, 0)
wb("wm", 0)
w16("px", 5)
w16("py", 5)
wb("gc", 1)
call("plot")
print("byte at row5:", uc.mem_read(0xA0000 + 5 * 80, 4).hex(" "))
w16("px", 13)
call("plot")
print("byte2:", uc.mem_read(0xA0000 + 5 * 80 + 1, 2).hex(" "))

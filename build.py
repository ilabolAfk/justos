"""JustOS build: assembles boot sector + kernel, packs a 1.44 MB image and
an ISO 9660 disc with an El Torito 1.44 MB floppy-emulation entry.

Usage:
    python build.py
    python build.py --verify
"""

import hashlib
import os
import struct
import sys

from asm import Assembler

SECTOR = 2048
FLOPPY_SIZE = 1474560
KERNEL_SECTORS = 48
BUILD_DATE = (2026, 12, 8, 12, 0, 0)

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "out")
ISO_PATH = os.path.join(HERE, "JustOS.iso")

GLYPHS = {
    " ": ["....."] * 7,
    "!": ["..#..", "..#..", "..#..", "..#..", "..#..", ".....", "..#.."],
    "'": ["..#..", "..#..", ".....", ".....", ".....", ".....", "....."],
    "(": ["...#.", "..#..", ".#...", ".#...", ".#...", "..#..", "...#."],
    ")": [".#...", "..#..", "...#.", "...#.", "...#.", "..#..", ".#..."],
    "*": [".....", "#.#.#", ".###.", "#####", ".###.", "#.#.#", "....."],
    "+": [".....", "..#..", "..#..", "#####", "..#..", "..#..", "....."],
    ",": [".....", ".....", ".....", ".....", ".....", "..#..", ".#..."],
    "-": [".....", ".....", ".....", "#####", ".....", ".....", "....."],
    ".": [".....", ".....", ".....", ".....", ".....", ".....", "..#.."],
    "/": ["....#", "....#", "...#.", "..#..", ".#...", "#....", "#...."],
    "0": [".###.", "#...#", "#..##", "#.#.#", "##..#", "#...#", ".###."],
    "1": ["..#..", ".##..", "..#..", "..#..", "..#..", "..#..", ".###."],
    "2": [".###.", "#...#", "....#", "...#.", "..#..", ".#...", "#####"],
    "3": ["####.", "....#", "....#", ".###.", "....#", "....#", "####."],
    "4": ["...#.", "..##.", ".#.#.", "#..#.", "#####", "...#.", "...#."],
    "5": ["#####", "#....", "####.", "....#", "....#", "#...#", ".###."],
    "6": [".###.", "#....", "#....", "####.", "#...#", "#...#", ".###."],
    "7": ["#####", "....#", "...#.", "..#..", ".#...", ".#...", ".#..."],
    "8": [".###.", "#...#", "#...#", ".###.", "#...#", "#...#", ".###."],
    "9": [".###.", "#...#", "#...#", ".####", "....#", "....#", ".###."],
    ":": [".....", "..#..", "..#..", ".....", "..#..", "..#..", "....."],
    ";": [".....", "..#..", "..#..", ".....", "..#..", "..#..", ".#..."],
    "<": ["....#", "...#.", "..#..", ".#...", "..#..", "...#.", "....#"],
    "=": [".....", ".....", "#####", ".....", "#####", ".....", "....."],
    ">": ["#....", ".#...", "..#..", "...#.", "..#..", ".#...", "#...."],
    "?": [".###.", "#...#", "....#", "...#.", "..#..", ".....", "..#.."],
    "%": ["##..#", "##..#", "...#.", "..#..", ".#...", "#..##", "#..##"],
    "A": [".###.", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
    "B": ["####.", "#...#", "#...#", "####.", "#...#", "#...#", "####."],
    "C": [".####", "#....", "#....", "#....", "#....", "#....", ".####"],
    "D": ["####.", "#...#", "#...#", "#...#", "#...#", "#...#", "####."],
    "E": ["#####", "#....", "#....", "####.", "#....", "#....", "#####"],
    "F": ["#####", "#....", "#....", "####.", "#....", "#....", "#...."],
    "G": [".####", "#....", "#....", "#.###", "#...#", "#...#", ".###."],
    "H": ["#...#", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
    "I": ["#####", "..#..", "..#..", "..#..", "..#..", "..#..", "#####"],
    "J": ["..###", "...#.", "...#.", "...#.", "...#.", "#..#.", ".##.."],
    "K": ["#...#", "#..#.", "#.#..", "##...", "#.#..", "#..#.", "#...#"],
    "L": ["#....", "#....", "#....", "#....", "#....", "#....", "#####"],
    "M": ["#...#", "##.##", "#.#.#", "#...#", "#...#", "#...#", "#...#"],
    "N": ["#...#", "##..#", "#.#.#", "#..##", "#...#", "#...#", "#...#"],
    "O": [".###.", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
    "P": ["####.", "#...#", "#...#", "####.", "#....", "#....", "#...."],
    "Q": [".###.", "#...#", "#...#", "#...#", "#.#.#", "#..#.", ".##.#"],
    "R": ["####.", "#...#", "#...#", "####.", "#.#..", "#..#.", "#...#"],
    "S": [".####", "#....", "#....", ".###.", "....#", "....#", "####."],
    "T": ["#####", "..#..", "..#..", "..#..", "..#..", "..#..", "..#.."],
    "U": ["#...#", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
    "V": ["#...#", "#...#", "#...#", "#...#", "#...#", ".#.#.", "..#.."],
    "W": ["#...#", "#...#", "#...#", "#...#", "#.#.#", "##.##", "#...#"],
    "X": ["#...#", "#...#", ".#.#.", "..#..", ".#.#.", "#...#", "#...#"],
    "Y": ["#...#", "#...#", ".#.#.", "..#..", "..#..", "..#..", "..#.."],
    "Z": ["#####", "....#", "...#.", "..#..", ".#...", "#....", "#####"],
}


def font_table():
    data = bytearray()
    for code in range(32, 91):
        ch = chr(code)
        rows = GLYPHS.get(ch, ["....."] * 7)
        for row in rows:
            byte = 0
            for i, cell in enumerate(row):
                if cell == "#":
                    byte |= 0x80 >> i
            data.append(byte)
        data.append(0)
    return bytes(data)


def scancode_table():
    table = bytearray(58)
    for i in range(10):
        table[0x02 + i] = ord("1") + i if i < 9 else ord("0")
    for i, ch in enumerate("QWERTYUIOP"):
        table[0x10 + i] = ord(ch)
    for i, ch in enumerate("ASDFGHJKL"):
        table[0x1E + i] = ord(ch)
    for i, ch in enumerate("ZXCVBNM"):
        table[0x2C + i] = ord(ch)
    table[0x01] = 0x1B
    table[0x0C] = ord("-")
    table[0x0D] = ord("=")
    table[0x0E] = 0x08
    table[0x0F] = 0x09
    table[0x1A] = ord("[")
    table[0x1B] = ord("]")
    table[0x1C] = 0x0D
    table[0x27] = ord(";")
    table[0x28] = ord("'")
    table[0x29] = ord("`")
    table[0x2B] = ord("\\")
    table[0x33] = ord(",")
    table[0x34] = ord(".")
    table[0x35] = ord("/")
    table[0x37] = ord("*")
    table[0x39] = ord(" ")
    return bytes(table)


CURSOR = [
    0xC000, 0xE000, 0xF000, 0xF800, 0xFC00, 0xFE00, 0xFF00, 0xFF80,
    0xFFC0, 0xFFE0, 0xFF00, 0xEE00, 0xC700, 0x0700, 0x0380, 0x0100,
]

MESSAGES = {
    "BANNER": b"JUSTOS 0.2  REAL-MODE SHELL\r\nOWN BOOT, OWN SHELL, OWN GUI.\r\n\r\n",
    "HINT": b"TYPE HELP FOR COMMANDS.\r\n\r\n",
    "PROMPT": b"JUSTOS> ",
    "S_HELP": (b"COMMANDS:\r\n"
               b"  HELP     THIS LIST\r\n"
               b"  VER      VERSION\r\n"
               b"  CLS      CLEAR SCREEN\r\n"
               b"  MEM      MEMORY INFO\r\n"
               b"  ECHO X   PRINT X\r\n"
               b"  GUI      GRAPHIC MODE (ESC OR CLOSE BOX TO RETURN)\r\n"
               b"  REBOOT   RESTART\r\n"
               b"  TIME     CLOCK\r\n"
               b"  DATE     DATE\r\n"
               b"  BEEP     SPEAKER\r\n"
               b"  EXEC     RUN DEMO SCRIPT\r\n"),
    "S_VER": b"JUSTOS 0.2  16-BIT REAL MODE  640K",
    "S_MEM": b"BASE 640K, VIDEO 38400 BYTES AT A000, KERNEL AT 8000",
    "S_UNKNOWN": b"UNKNOWN COMMAND. TYPE HELP.",
    "C_HELP": b"HELP",
    "C_VER": b"VER",
    "C_CLS": b"CLS",
    "C_MEM": b"MEM",
    "C_ECHO": b"ECHO",
    "C_GUI": b"GUI",
    "C_REBOOT": b"REBOOT",
    "M_MENU": b"JUSTOS   FILE   EDIT   VIEW   SPECIAL",
    "M_TITLE": b"SYSTEM DISK",
    "M_ITEMS": b"5 ITEMS",
    "M_DISK": b"232K IN DISK",
    "M_AVAIL": b"167K AVAILABLE",
    "M_EMPTY": b"EDIT",
    "M_SYSTEM": b"SNAKE",
    "M_COPY": b"PONG",
    "M_SYSDISK": b"SYSTEM DISK",
    "M_TRASH": b"TRASH",
    "M_HINT": b"DRAG TITLE   BOX CLOSES   ESC EXIT",
    "M_FILES": b"JUSTOS FILES",
    "M_FS_HINT": b"CLICK A ROW TO OPEN   BOX RESTORES",
    "M_BTN_EDIT": b"EDIT",
    "M_BTN_SNAKE": b"SNAKE",
    "M_BTN_PONG": b"PONG",
    "M_ABOUT": b"ABOUT",
    "M_CLOSE": b"CLOSE",
    "M_QUIT": b"QUIT",
    "M_DLG1": b"JUSTOS 0.2",
    "M_DLG2": b"16-BIT REAL MODE, OWN CODE",
    "M_DLG3": b"CLICK TO CLOSE",
    "C_APPS": b"APPS",
    "C_TIME": b"TIME",
    "C_DATE": b"DATE",
    "C_BEEP": b"BEEP",
    "C_EXEC": b"EXEC",
    "C_DIR": b"DIR",
    "C_TYPE": b"TYPE",
    "C_DEL": b"DEL",
    "S_NOFILE": b"FILE NOT FOUND.",
    "C_RUN": b"RUN",
    "S_NOAPP": b"NO SUCH APP. TRY APPS.",
    "S_BADAPP": b"BAD APP FORMAT.",
    "SNAKE_TITLE": b"SNAKE   W/A/S/D MOVE   ESC:QUIT",
    "SNAKE_OVER": b"GAME OVER. PRESS ANY KEY.",
    "PONG_TITLE": b"PONG   W/S PADDLE   ESC:QUIT",
    "PONG_OVER": b"GAME OVER. PRESS ANY KEY.",
}


def _sample():
    lines = ["# JUSTOS EDITOR", "IF X > 0 THEN PRINT X", "DEF MAIN(): PRINT HELLO"]
    out = bytearray()
    for line in lines:
        out += line.ljust(80).encode()[:80]
    return bytes(out) + b"\x00"


def _status():
    row = list(" " * 80)
    for i, ch in enumerate("EDIT"):
        row[i] = ch
    for i, ch in enumerate("F1:MD  F2:C  F3:PY"):
        row[30 + i] = ch
    for i, ch in enumerate("ESC:EXIT"):
        row[60 + i] = ch
    return "".join(row).encode()


MESSAGES["SCRIPT_DATA"] = b"PRINT JUSTOS SCRIPT DEMO\nBEEP\nWAIT\nPRINT STEP TWO DONE\nEND"
MESSAGES["SAMPLE"] = _sample()
MESSAGES["ST_TEXT"] = _status()


def db(values):
    return ",".join(str(v & 0xFF) for v in values)


BOOT_ASM = """
entry:
    cli
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7C00
    sti
    mov si, bs_msg
    call bs_puts
    xor ah, ah
    mov dl, 0
    int 0x13
    mov bx, 0x8000
    mov byte ptr [bs_sec], 2
    mov byte ptr [bs_head], 0
    mov byte ptr [bs_cyl], 0
    mov word ptr [bs_count], 48
bs_read:
    mov ah, 2
    mov al, 1
    mov ch, byte ptr [bs_cyl]
    mov cl, byte ptr [bs_sec]
    mov dh, byte ptr [bs_head]
    mov dl, 0
    int 0x13
    jc bs_error
    add bx, 512
    inc byte ptr [bs_sec]
    cmp byte ptr [bs_sec], 19
    jb bs_next
    mov byte ptr [bs_sec], 1
    xor byte ptr [bs_head], 1
    cmp byte ptr [bs_head], 0
    jne bs_next
    inc byte ptr [bs_cyl]
bs_next:
    dec word ptr [bs_count]
    jnz bs_read
    jmp 0x0000:0x8000
bs_error:
    mov si, bs_err
    call bs_puts
bs_halt:
    jmp bs_halt
bs_puts:
    lodsb
    test al, al
    jz bs_puts_done
    mov ah, 0x0E
    int 0x10
    jmp bs_puts
bs_puts_done:
    ret
bs_msg: db {{BS_MSG}}
bs_err: db {{BS_ERR}}
bs_sec: db 0
bs_head: db 0
bs_cyl: db 0
bs_count: dw 0
"""


def make_boot_sector():
    src = BOOT_ASM.replace("{{BS_MSG}}", db(b"JustOS boot\r\n\x00"))
    src = src.replace("{{BS_ERR}}", db(b"\r\nBoot error.\r\n\x00"))
    code, _ = Assembler(0x7C3E).assemble(src)
    if len(code) > 510 - 62:
        raise RuntimeError("boot loader too large: %d bytes" % len(code))

    bs = bytearray(512)
    bs[0:3] = b"\xEB\x3C\x90"
    bs[3:11] = b"JUSTOS1 "
    struct.pack_into("<H", bs, 11, 512)
    bs[13] = 1
    struct.pack_into("<H", bs, 14, 1)
    bs[16] = 2
    struct.pack_into("<H", bs, 17, 224)
    struct.pack_into("<H", bs, 19, 2880)
    bs[21] = 0xF0
    struct.pack_into("<H", bs, 22, 9)
    struct.pack_into("<H", bs, 24, 18)
    struct.pack_into("<H", bs, 26, 2)
    struct.pack_into("<I", bs, 28, 0)
    struct.pack_into("<I", bs, 32, 0)
    bs[36] = 0x00
    bs[37] = 0x00
    bs[38] = 0x29
    struct.pack_into("<I", bs, 39, 0x4A555354)
    bs[43:54] = b"JUSTOS 0.2 "
    bs[54:62] = b"FAT12   "
    bs[62:62 + len(code)] = code
    bs[510] = 0x55
    bs[511] = 0xAA
    return bytes(bs)


def substitute(src):
    src = src.replace("{{BUF1920}}", ",".join(["0"] * 1920))
    src = src.replace("{{BODY200}}", ",".join(["0"] * 200))
    src = src.replace("{{ZEROS512}}", ",".join(["0"] * 512))
    for name, data in MESSAGES.items():
        payload = data if data.endswith(b"\x00") else data + b"\x00"
        src = src.replace("{{%s}}" % name, db(payload))
    return src


def build_kernel(apptab=b"\x00"):
    src = open(os.path.join(HERE, "kernel.asm"), "r", encoding="utf-8").read()
    src = src.replace("{{APPTAB}}", db(apptab))
    src = src.replace("{{FONT}}", db(font_table()))
    src = src.replace("{{SCAN}}", db(scancode_table()))
    src = src.replace("{{CURSOR}}", ",".join(str(v) for v in CURSOR))
    src = src.replace("{{ZEROS64}}", ",".join(["0"] * 64))
    src = substitute(src)
    if "{{" in src:
        raise RuntimeError("unresolved placeholder in kernel.asm")
    code, table = Assembler(0x8000).assemble(src)
    return code, table


APP_NAMES = [("EDIT", "edit.asm"), ("SNAKE", "snake.asm"), ("PONG", "pong.asm")]
APP_BASE = 49
APP_SECTORS = 8


def assemble_app(fname):
    path = os.path.join(HERE, "apps", fname)
    src = open(path, "r", encoding="utf-8").read()
    src = substitute(src)
    if "{{" in src:
        raise RuntimeError("unresolved placeholder in " + fname)
    code, table = Assembler(0x2020).assemble(src)
    if len(code) > APP_SECTORS * 512 - 32:
        raise RuntimeError("app too large: %s %d bytes" % (fname, len(code)))
    return code


def make_app(name, code):
    hdr = b"JAPP" + bytes([1, 0])
    hdr += struct.pack("<H", 32) + struct.pack("<H", len(code))
    hdr += name.encode().ljust(12, b"\x00") + b"\x00" * 10
    blob = hdr + code
    return blob.ljust(APP_SECTORS * 512, b"\x00")


def make_floppy(kernel, apps):
    img = bytearray(FLOPPY_SIZE)
    img[0:512] = make_boot_sector()
    limit = KERNEL_SECTORS * 512
    if len(kernel) > limit:
        raise RuntimeError("kernel too large: %d > %d" % (len(kernel), limit))
    img[512:512 + len(kernel)] = kernel
    for lba, blob in apps:
        img[lba * 512:(lba + APP_SECTORS) * 512] = blob
    return bytes(img)


def pad64(data, fill=0xFF):
    data = bytes(data)
    return data + bytes([fill]) * (64 - len(data))


def make_z80_rom():
    body = bytes.fromhex("F331FFFF2112007EB72805D3012318F718FE")
    return pad64(body + b"JustOS Z80\r\n\x00")


def make_6502_rom():
    body = bytes.fromhex("D8A2FF9AA000B91380F0058D01F0C84C0680")
    body += bytes.fromhex("4C1080")
    return pad64(body + b"JustOS 6502\r\n\x00")


def make_6809_rom():
    body = bytes.fromhex("1A5010CE7FFF8EC014A6802705B7FF0020F7")
    body += bytes.fromhex("20FE")
    return pad64(body + b"JustOS 6809\r\n\x00")


README_TXT = """JustOS disc image
=================

M8086.IMG  1.44 MB image: boot sector + kernel + applications.
Z80.ROM    64-byte Z80 stub.
M6502.ROM  64-byte 6502 stub.
M6809.ROM  64-byte 6809 stub.
BUILD.PY   generator: python build.py

Shell commands: HELP, VER, CLS, MEM, ECHO X, GUI, APPS, RUN <name>, REBOOT.
Applications: EDIT (editor), SNAKE, PONG.

Application format (JAPP), 32-byte header then code:
  0  'JAPP'
  4  version
  5  flags
  6  entry offset (word, from image start)
  8  size (word)
 10  name (12 bytes)
 22  reserved
Code is loaded at 0x0000:0x2000 and entered at 0x2000 + entry.

System calls (int 0x60, function in AH):
  0 putc AL      1 getkey -> AL     2 clear screen
  3 puts SI      4 cursor DH/DL     5 exit to shell
  6 poll key -> AL (0 if none)

Keys: ESC 0x1B, arrows 0x80-0x83, F1-F3 0x84-0x86, DEL 0x87.
GUI: 640x480 mono, Classic Mac style. ESC or the title bar returns.
""".encode("utf-8")


def both16(v):
    return struct.pack("<H", v) + struct.pack(">H", v)


def both32(v):
    return struct.pack("<I", v) + struct.pack(">I", v)


def date7(dt=BUILD_DATE):
    y, m, d, hh, mm, ss = dt
    return bytes([y - 1900, m, d, hh, mm, ss, 0])


def date17(dt=BUILD_DATE):
    y, m, d, hh, mm, ss = dt
    return ("%04d%02d%02d%02d%02d%02d00" % (y, m, d, hh, mm, ss)).encode() + b"\x00"


def dirrec(name, extent, size, flags):
    rec = bytearray(b"\x00\x00")
    rec += both32(extent)
    rec += both32(size)
    rec += date7()
    rec += bytes([flags, 0, 0])
    rec += both16(1)
    rec.append(len(name))
    rec += name
    if len(rec) % 2:
        rec += b"\x00"
    rec[0] = len(rec)
    return bytes(rec)


def make_pvd(volume_space, path_table_size, l_path_lba, m_path_lba, root_rec):
    s = bytearray(SECTOR)
    s[0] = 1
    s[1:6] = b"CD001"
    s[6] = 1
    s[8:40] = b" " * 32
    s[40:72] = b"JUSTOS".ljust(32, b" ")
    s[80:88] = both32(volume_space)
    s[120:124] = both16(1)
    s[124:128] = both16(1)
    s[128:132] = both16(SECTOR)
    s[132:140] = both32(path_table_size)
    s[140:144] = struct.pack("<I", l_path_lba)
    s[148:152] = struct.pack(">I", m_path_lba)
    s[156:190] = root_rec
    s[190:318] = b" " * 128
    s[318:446] = b" " * 128
    s[446:574] = b" " * 128
    s[574:702] = b" " * 128
    s[702:739] = b" " * 37
    s[739:776] = b" " * 37
    s[776:813] = b" " * 37
    s[813:830] = date17()
    s[830:847] = date17()
    s[847:864] = b"0" * 16 + b"\x00"
    s[864:881] = date17()
    s[881] = 1
    return bytes(s)


def make_boot_vd(catalog_lba):
    s = bytearray(SECTOR)
    s[1:6] = b"CD001"
    s[6] = 1
    s[7:39] = b"EL TORITO SPECIFICATION".ljust(32, b"\x00")
    s[39:71] = b"\x00" * 32
    s[71:75] = struct.pack("<I", catalog_lba)
    return bytes(s)


def make_terminator():
    s = bytearray(SECTOR)
    s[0] = 255
    s[1:6] = b"CD001"
    s[6] = 1
    return bytes(s)


def make_path_table(extent, big_endian=False):
    pack = ">I" if big_endian else "<I"
    pack16 = ">H" if big_endian else "<H"
    body = (bytes([1, 0]) + struct.pack(pack, extent) + struct.pack(pack16, 1)
            + b"\x00" + b"\x00")
    return body.ljust(SECTOR, b"\x00")


def make_catalog(boot_lba):
    cat = bytearray(SECTOR)
    cat[0] = 0x01
    cat[1] = 0x00
    cat[4:28] = b"JustOS 1.44MB".ljust(24, b"\x00")
    cat[30] = 0x55
    cat[31] = 0xAA
    words = struct.unpack("<16H", bytes(cat[0:32]))
    cat[28:30] = struct.pack("<H", (-sum(words)) & 0xFFFF)
    e = 32
    cat[e] = 0x88
    cat[e + 1] = 0x02
    cat[e + 6:e + 8] = struct.pack("<H", 1)
    cat[e + 8:e + 12] = struct.pack("<I", boot_lba)
    return bytes(cat)


def build():
    os.makedirs(OUT, exist_ok=True)

    apps = []
    lba = APP_BASE
    for name, fname in APP_NAMES:
        apps.append((lba, make_app(name, assemble_app(fname))))
        lba += APP_SECTORS

    apptab = bytes([len(apps)])
    for (name, _), (alba, _) in zip(APP_NAMES, apps):
        apptab += name.encode().ljust(12, b"\x00")
        apptab += struct.pack("<HH", alba, APP_SECTORS)

    kernel, table = build_kernel(apptab)
    import json
    with open(os.path.join(OUT, "labels.json"), "w") as f:
        json.dump({k: 0x8000 + v for k, v in table.items()}, f)
    floppy = make_floppy(kernel, apps)

    artifacts = [
        ("M6502.ROM", make_6502_rom()),
        ("M6809.ROM", make_6809_rom()),
        ("M8086.IMG", floppy),
        ("README.TXT", README_TXT),
        ("Z80.ROM", make_z80_rom()),
        ("BUILD.PY", open(os.path.abspath(__file__), "rb").read()),
    ]
    for name, data in artifacts:
        with open(os.path.join(OUT, name), "wb") as f:
            f.write(data)

    base = 23
    placed = []
    lba = base
    for name, data in artifacts:
        placed.append((name, lba, len(data), data))
        lba += (len(data) + SECTOR - 1) // SECTOR
    total = lba

    root_lba = 22
    catalog_lba = 19

    root = bytearray()
    root += dirrec(b"\x00", root_lba, SECTOR, 0x02)
    root += dirrec(b"\x01", root_lba, SECTOR, 0x02)
    for name, flba, size, _ in placed:
        root += dirrec(name.encode() + b";1", flba, size, 0x00)
    root = bytes(root).ljust(SECTOR, b"\x00")

    image = bytearray(b"\x00" * (16 * SECTOR))
    image += make_pvd(total, 10, 20, 21, dirrec(b"\x00", root_lba, SECTOR, 0x02))
    image += make_boot_vd(catalog_lba)
    image += make_terminator()
    image += make_catalog(placed[2][1])
    image += make_path_table(root_lba)
    image += make_path_table(root_lba, True)
    image += root
    for name, flba, size, data in placed:
        if len(image) // SECTOR != flba:
            raise AssertionError("extent mismatch: " + name)
        image += data
        image += b"\x00" * ((-len(data)) % SECTOR)

    with open(ISO_PATH, "wb") as f:
        f.write(image)
    return ISO_PATH, placed, kernel, table


def verify(path):
    data = open(path, "rb").read()
    errors = []

    def check(cond, msg):
        if not cond:
            errors.append(msg)

    check(len(data) % SECTOR == 0, "size is not a multiple of 2048")
    pvd = data[16 * SECTOR:17 * SECTOR]
    check(pvd[0] == 1 and pvd[1:6] == b"CD001", "bad primary volume descriptor")
    check(struct.unpack_from("<I", pvd, 80)[0] == len(data) // SECTOR,
          "volume space size mismatch")
    bvd = data[17 * SECTOR:18 * SECTOR]
    check(bvd[0] == 0 and bvd[7:39].rstrip(b"\x00") == b"EL TORITO SPECIFICATION",
          "bad boot record descriptor")
    catalog_lba = struct.unpack_from("<I", bvd, 71)[0]
    cat = data[catalog_lba * SECTOR:(catalog_lba + 1) * SECTOR]
    check(sum(struct.unpack("<16H", cat[0:32])) & 0xFFFF == 0,
          "catalog checksum is wrong")
    check(cat[32] == 0x88 and cat[33] == 0x02, "bad boot entry")
    boot_lba = struct.unpack_from("<I", cat, 40)[0]
    boot = data[boot_lba * SECTOR:boot_lba * SECTOR + FLOPPY_SIZE]
    check(boot[510:512] == b"\x55\xAA", "boot image has no 0x55AA")
    check(boot[62:65] != b"\x00\x00\x00", "boot loader looks empty")
    return errors, boot_lba


def main():
    if "--verify" in sys.argv:
        errors, boot_lba = verify(ISO_PATH)
        if errors:
            print("FAIL")
            for e in errors:
                print("  -", e)
            return 1
        print("OK: JustOS.iso valid, boot image at LBA", boot_lba)
        print("sha256:", hashlib.sha256(open(ISO_PATH, "rb").read()).hexdigest())
        return 0

    path, placed, kernel, table = build()
    print("kernel: %d bytes, labels: %d" % (len(kernel), len(table)))
    print("labels:", ", ".join("%s=0x%04X" % (k, 0x8000 + v)
                               for k, v in sorted(table.items())))
    print("iso:", path, os.path.getsize(path), "bytes")
    errors, boot_lba = verify(path)
    if errors:
        print("VERIFY FAIL")
        for e in errors:
            print("  -", e)
        return 1
    print("verify: OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())

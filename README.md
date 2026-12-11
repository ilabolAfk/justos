# JustOS

16-bit real-mode operating system with its own boot loader, shell, GUI and
application format. Built from source on any machine with Python 3.10+ and
`pip install keystone-engine`.

## Build

```
python build.py          # builds out/ and JustOS.iso
python build.py --verify # re-reads the ISO and checks structures
```

`build.py` assembles the boot sector and the kernel, packs a 1.44 MB FAT12
image, assembles the bundled applications into `JAPP` blobs and writes an
ISO 9660 disc with an El Torito (1.44 MB floppy emulation) entry.

## Run

* VirtualBox / QEMU / 86Box: attach `JustOS.iso` as a CD-ROM and boot.
* USB stick on a BIOS/CSM machine: write `out/M8086.IMG` with `dd`.
* UEFI-only firmware without CSM cannot boot a 16-bit OS; this is a hardware
  limit, not a build option.

## Shell

| Command | Action |
|---|---|
| `HELP` | command list |
| `VER` | version |
| `CLS` | clear screen |
| `MEM` | memory map |
| `ECHO X` | print text |
| `GUI` | graphic mode |
| `APPS` | list applications |
| `RUN NAME` | start an application |
| `TIME` / `DATE` | CMOS clock |
| `BEEP` | PC speaker |
| `EXEC` | run the built-in demo script |
| `REBOOT` | reset |

## GUI

640x480, 1 bit per pixel, Classic Mac style. Menu bar, window with title
stripes, drag by title, close box, zoom box to a full-screen file list,
taskbar with application buttons, PS/2 mouse, XOR cursor.

Keys: `Esc` leaves the GUI, arrows `0x80..0x83`, `F1..F4` `0x84..0x88`.

## Application format (JAPP)

32-byte header, then code:

| Offset | Field |
|---|---|
| 0 | `JAPP` |
| 4-5 | version, flags |
| 6-7 | entry offset (word) |
| 8-9 | code size (word) |
| 10-21 | name |

Loaded at `0x0000:0x2000`, entered at `0x2000 + entry`.

## System calls (`int 0x60`, function in `AH`)

| AH | Function |
|---|---|
| 0 | putc (AL) |
| 1 | getkey, blocks, result in AL |
| 2 | clear screen |
| 3 | puts (SI) |
| 4 | set cursor (DH/DL) |
| 5 | exit to shell |
| 6 | poll key, AL=0 if none |

## Layout

```
build.py       build: boot sector, kernel, apps, floppy, ISO
asm.py         two-pass 16-bit assembler over Keystone
kernel.asm     kernel: shell, GUI, loader, syscalls
apps/edit.asm  editor
apps/snake.asm snake
apps/pong.asm  pong
font.py        not used, font data lives in build.py
```

## Tests

```
python test_typing.py    # shell input and commands
python test_apps.py      # APPS / RUN
python test_gui_func.py  # drag, menus, Esc
python test_full.py      # fullscreen finder and launch
python stress_gui.py     # random mouse traffic
python stress_shell.py   # junk scancodes
```

Tests need `pip install unicorn`; they read `out/labels.json` produced by the
build so that kernel variable addresses stay in sync with the image.

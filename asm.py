"""Minimal two-pass 16-bit assembler on top of Keystone.

Keystone's 16-bit mode emits 0x66-prefixed 32-bit branches and has no db/dw
directives, so branches and data are encoded here; everything else goes
through Keystone. Label offsets are iterated until instruction sizes settle.

Source format: one instruction or directive per line, labels as "name:".
"""

import re

from keystone import Ks, KS_ARCH_X86, KS_MODE_16, KsError

LABEL_RE = re.compile(r"^([A-Za-z_.][A-Za-z0-9_.]*):\s*(.*)$")
TOKEN_RE = re.compile(r"\b[A-Za-z_.][A-Za-z0-9_.]*\b")

COND = {
    "jo": 0, "jno": 1, "jb": 2, "jc": 2, "jnae": 2, "jae": 3, "jnb": 3,
    "jnc": 3, "je": 4, "jz": 4, "jne": 5, "jnz": 5, "jbe": 6, "jna": 6,
    "ja": 7, "jnbe": 7, "js": 8, "jns": 9, "jp": 10, "jnp": 11, "jl": 12,
    "jnge": 12, "jge": 13, "jnl": 13, "jle": 14, "jng": 14, "jg": 15,
    "jnle": 15,
}


class AsmError(Exception):
    pass


class Assembler:
    def __init__(self, org):
        self.org = org
        self.force_near = False
        self.ks = Ks(KS_ARCH_X86, KS_MODE_16)

    def _split(self, src):
        items = []
        for raw in src.splitlines():
            line = raw.split(";")[0].strip()
            if not line:
                continue
            labels = []
            while True:
                m = LABEL_RE.match(line)
                if not m:
                    break
                labels.append(m.group(1))
                line = m.group(2).strip()
            items.append((labels, line))
        return items

    def _render(self, text, table, names):
        def repl(m):
            token = m.group(0)
            if token in names:
                return str(self.org + table.get(token, 0))
            return token
        return TOKEN_RE.sub(repl, text)

    def _data(self, kind, args):
        size = {"db": 1, "dw": 2, "dd": 4}[kind]
        out = bytearray()
        for token in args.split(","):
            token = token.strip()
            if not token:
                continue
            try:
                value = int(token, 0)
            except ValueError:
                raise AsmError("bad data value: %r" % token)
            out += (value & ((1 << (size * 8)) - 1)).to_bytes(size, "little")
        return bytes(out)

    def _branch(self, mnem, rest, addr):
        parts = rest.split()
        short = False
        if parts and parts[0] == "short":
            short = True
            parts = parts[1:]
        if not parts:
            raise AsmError("branch without target: " + mnem)
        target = int(parts[0], 0)
        if mnem == "jmp":
            rel = target - (addr + 3)
            if self.force_near:
                return bytes([0xE9]) + (rel & 0xFFFF).to_bytes(2, "little")
            if short:
                rel8 = target - (addr + 2)
                if not -128 <= rel8 <= 127:
                    raise AsmError("short jmp out of range")
                return bytes([0xEB, rel8 & 0xFF])
            return bytes([0xE9]) + (rel & 0xFFFF).to_bytes(2, "little")
        if mnem == "call":
            rel = target - (addr + 3)
            return bytes([0xE8]) + (rel & 0xFFFF).to_bytes(2, "little")
        cond = COND[mnem]
        rel8 = target - (addr + 2)
        if not self.force_near and (short or -120 <= rel8 <= 120):
            if not -128 <= rel8 <= 127:
                raise AsmError("short jcc out of range: " + mnem)
            return bytes([0x70 + cond, rel8 & 0xFF])
        rel16 = target - (addr + 5)
        return bytes([0x70 + (cond ^ 1), 0x03, 0xE9]) + (rel16 & 0xFFFF).to_bytes(2, "little")

    def _encode(self, text, offset, table, names):
        src = self._render(text, table, names).strip()
        addr = self.org + offset
        low = src.lower()

        if low.startswith(("db ", "dw ", "dd ")):
            kind, rest = low.split(None, 1)
            return self._data(kind, rest)

        if low in ("ret", "retf"):
            return bytes([0xC3]) if low == "ret" else bytes([0xCB])
        m = re.match(r"^ret\s+(\S+)$", low)
        if m:
            return bytes([0xC2]) + (int(m.group(1), 0) & 0xFFFF).to_bytes(2, "little")

        m = re.match(r"^jmp\s+0x([0-9a-f]+):0x([0-9a-f]+)$", low)
        if m:
            segment = int(m.group(1), 16) & 0xFFFF
            offset = int(m.group(2), 16) & 0xFFFF
            return bytes([0xEA]) + offset.to_bytes(2, "little") + segment.to_bytes(2, "little")

        m = re.match(r"^(jmp|call)\s+(short\s+)?(\S+)$", low)
        if m and ":" not in m.group(3) and re.fullmatch(r"-?\d+", m.group(3)):
            rest = ("short " + m.group(3)) if m.group(2) else m.group(3)
            return self._branch(m.group(1), rest, addr)
        m = re.match(r"^loop\s+(.*)$", low)
        if m:
            target = int(m.group(1), 0)
            rel = target - (addr + 2)
            if not -128 <= rel <= 127:
                rel = 0
            return bytes([0xE2, rel & 0xFF])
        m = re.match(r"^jcxz\s+(.*)$", low)
        if m:
            target = int(m.group(1), 0)
            rel = target - (addr + 2)
            if not -128 <= rel <= 127:
                rel = 0
            return bytes([0xE3, rel & 0xFF])

        m = re.match(r"^([a-z]+)\s+(.*)$", low)
        if m and m.group(1) in COND:
            return self._branch(m.group(1), m.group(2), addr)

        try:
            enc, _ = self.ks.asm(src, addr)
        except KsError as exc:
            raise AsmError("%s  [at 0x%04X: %s]" % (exc, addr, text))
        if not enc:
            raise AsmError("empty encoding at 0x%04X: %s" % (addr, text))
        return bytes(enc)

    def assemble(self, src):
        items = self._split(src)
        names = set()
        for labels, _ in items:
            names.update(labels)

        table = {n: 0 for n in names}
        for _ in range(40):
            offsets = {}
            offset = 0
            for labels, text in items:
                for name in labels:
                    offsets[name] = offset
                if text:
                    offset += len(self._encode(text, offset, table, names))
            if offsets == table:
                break
            table = offsets
        else:
            raise AsmError("label offsets did not converge")

        for attempt in range(2):
            out = bytearray()
            table = offsets
            drift = False
            for labels, text in items:
                for name in labels:
                    if table[name] != len(out):
                        drift = True
                if text:
                    out += self._encode(text, len(out), table, names)
            if not drift:
                return bytes(out), table
            self.force_near = True
            table = {n: 0 for n in names}
            for _ in range(40):
                new_offsets = {}
                offset = 0
                for labels, text in items:
                    for name in labels:
                        new_offsets[name] = offset
                    if text:
                        offset += len(self._encode(text, offset, table, names))
                if new_offsets == table:
                    break
                table = new_offsets
            offsets = new_offsets
        raise AsmError("assembly did not stabilise")

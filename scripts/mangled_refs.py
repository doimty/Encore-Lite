#!/usr/bin/env python3
"""Decode the mangled type name a metadata accessor was handed, and say which imports it needs.

  mangled_refs.py <Mach-O> <name vmaddr>...

Symbolic references (0x01 direct, 0x02 through a GOT slot) are resolved to local offsets or bound symbol names,
so a type that is NULL on the target because of a weak import stands out. Addresses are those of the
unrewritten layout (0x100000000 base), as llvm-objdump prints them.
"""
import re
import struct
import subprocess
import sys


def segments(data):
    ncmds = struct.unpack_from('<I', data, 16)[0]
    off, segs = 32, []
    for _ in range(ncmds):
        cmd, size = struct.unpack_from('<II', data, off)
        if cmd == 0x19:
            name = data[off + 8:off + 24].rstrip(b'\0').decode()
            vm, vs, fo, fs = struct.unpack_from('<QQQQ', data, off + 24)
            segs.append((name, vm, vs, fo, fs))
        off += size
    return segs


def fileoff(segs, addr):
    for _, vm, vs, fo, fs in segs:
        if vm <= addr < vm + fs:
            return fo + addr - vm
    raise ValueError('address %#x not in file' % addr)


def binds(path):
    out = subprocess.run(['ipsw', 'macho', 'info', '--fixups', path], capture_output=True, text=True).stdout
    table = {}
    for line in out.splitlines():
        m = re.match(r'0x([0-9a-fA-F]+):\s+raw:.*?bind.*?addend: -?\w+\)\s+(.*)', line)
        if m:
            table[int(m.group(1), 16)] = m.group(2).strip()
    return table


def decode(data, segs, table, addr):
    out, imports, p = '', [], addr
    while True:
        c = data[fileoff(segs, p)]
        if c == 0:
            break
        if 1 <= c <= 0x17:
            rel = struct.unpack_from('<i', data, fileoff(segs, p + 1))[0]
            target = p + 1 + rel
            if c == 2:
                slot_off = fileoff(segs, target)
                name = table.get(slot_off) or table.get(target)
                out += ' {indirect %s} ' % (name or 'local@%#x' % target)
                if name:
                    imports.append(name)
            else:
                out += ' {kind %d local %#x} ' % (c, target)
            p += 5
        elif 0x18 <= c <= 0x1f:
            out += ' {abs} '
            p += 9
        else:
            out += chr(c)
            p += 1
    return out, imports


def main():
    path = sys.argv[1]
    data = open(path, 'rb').read()
    segs = segments(data)
    table = binds(path)
    for arg in sys.argv[2:]:
        text, imports = decode(data, segs, table, int(arg, 16))
        print(arg, repr(text))
        for i in imports:
            print('    imports', i)


if __name__ == '__main__':
    main()

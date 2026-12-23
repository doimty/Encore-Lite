#!/usr/bin/env python3
"""Write a diagnostics/typeprobe.c spec for a mangled name in a Mach-O (unrewritten addresses).

  typeprobe_spec.py <Mach-O> <name vmaddr> <length>
"""
import struct
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from mangled_refs import binds, fileoff, segments  # noqa: E402


def name_lines(data, segs, table, addr, length, label='full'):
    raw = bytearray(data[fileoff(segs, addr):fileoff(segs, addr) + length])
    lines = ['name ' + raw.hex()]
    i = 0
    while i < length:
        c = raw[i]
        if 1 <= c <= 0x17:
            ref = addr + i + 1
            rel = struct.unpack_from('<i', data, fileoff(segs, ref))[0]
            target = ref + rel
            if c == 2:
                symbol = (table.get(fileoff(segs, target)) or table.get(target) or '?/?').split('/', 1)[-1]
                lines.append('ref %d 02 %s' % (i, symbol))
            elif c == 0x0c:
                inner = struct.unpack_from('<i', data, fileoff(segs, target))[0]
                slot = target + inner
                proto = struct.unpack_from('<Q', data, fileoff(segs, slot))[0] & 0x7ffffffff
                if proto < 0x100000000:
                    proto += 0x100000000
                name = struct.unpack_from('<Q', data, fileoff(segs, proto + 8))[0] & 0x7ffffffff
                if name < 0x100000000:
                    name += 0x100000000
                off = fileoff(segs, name)
                lines.append('ref %d 0c %s' % (i, data[off:data.index(b'\0', off)].decode()))
            else:
                lines.append('# unsupported reference kind %#x at %d' % (c, i))
            i += 5
        else:
            i += 1
    lines.append('go ' + label)
    return lines


if __name__ == '__main__':
    binary, addr, length = sys.argv[1], int(sys.argv[2], 16), int(sys.argv[3])
    data = Path(binary).read_bytes()
    print('\n'.join(name_lines(data, segments(data), binds(binary), addr, length)))

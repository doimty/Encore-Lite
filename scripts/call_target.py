#!/usr/bin/env python3
"""Name the import behind the call that precedes a return address (a NULL-pc crash).

  call_target.py <Mach-O> <image offset of the return address>...

Follows `bl stub` (stub: adrp/ldr/br) or a GOT load feeding `blr`, and prints the bound symbol and library.
"""
import struct
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import macho  # noqa: E402
from mangled_refs import binds, fileoff, segments  # noqa: E402


def adrp_target(insn, pc):
    imm = ((insn >> 29) & 3) | (((insn >> 5) & 0x7FFFF) << 2)
    if imm & (1 << 20):
        imm -= 1 << 21
    return (pc & ~0xFFF) + (imm << 12)


def word(data, segs, addr):
    return struct.unpack_from('<I', data, fileoff(segs, addr))[0]


def slot_of_stub(data, segs, stub):
    a, b = word(data, segs, stub), word(data, segs, stub + 4)
    if (a & 0x9F000000) == 0x90000000 and (b & 0xFFC00000) == 0xF9400000:
        return adrp_target(a, stub) + ((b >> 10) & 0xFFF) * 8
    return None


def main():
    path = sys.argv[1]
    data = Path(path).read_bytes()
    segs = segments(data)
    table = binds(path)
    base = next(vm for name, vm, *_ in segs if name == '__TEXT')

    def bound(slot):
        return table.get(fileoff(segs, slot)) or table.get(slot) or '(not an import)'

    for arg in sys.argv[2:]:
        ret = base + int(arg, 16)
        call = ret - 4
        insn = word(data, segs, call)
        if (insn & 0xFC000000) == 0x94000000:
            imm = insn & 0x3FFFFFF
            if imm & (1 << 25):
                imm -= 1 << 26
            target = call + imm * 4
            slot = slot_of_stub(data, segs, target)
            print('%s: bl %#x -> %s' % (arg, target, bound(slot) if slot else 'local function'))
            continue
        # blr xN: find the adrp/ldr that loaded it
        pages = {}
        found = None
        for pc in range(call - 4 * 40, call, 4):
            w = word(data, segs, pc)
            if (w & 0x9F000000) == 0x90000000:
                pages[w & 31] = adrp_target(w, pc)
            elif (w & 0xFFC00000) == 0xF9400000 and ((w >> 5) & 31) in pages:
                slot = pages[(w >> 5) & 31] + ((w >> 10) & 0xFFF) * 8
                name = bound(slot)
                if name != '(not an import)':
                    found = (w & 31, name)
                    if (w & 31) == ((insn >> 5) & 31):
                        break
        print('%s: indirect call; last import loaded: %s' % (arg, found))


if __name__ == '__main__':
    main()

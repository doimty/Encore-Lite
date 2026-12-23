#!/usr/bin/env python3
"""Find which SwiftUI/SwiftUICore functions reference (a) gap selectors (selref loads) and (b) missing UIKit
imports (GOT/auth_got slot loads).  Static linear scan of __text with ADRP register tracking; function = nearest
preceding symbol from nm -n.  Output: build/modern/uikitseam/xrefs.json
    {"sel": {selector: {image: [func,...]}}, "sym": {symbol: {image: [func,...]}}}
Run with python3 -P (needs numpy).
"""
import bisect
import json
import struct
import subprocess
import sys
from collections import defaultdict
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(Path(__file__).parent))
from machoobjc import Macho, exports  # noqa: E402

OUT = ROOT / 'build/modern/uikitseam'
IMAGES = {'SwiftUI': '/tmp/h27/x/SwiftUI', 'SwiftUICore': '/tmp/h27/x/SwiftUICore'}


def load_selmap():
    m = {}
    for line in open('/tmp/uikitseam/sel27.txt'):
        a, _, n = line.rstrip('\n').partition(': ')
        if a.startswith('0x'):
            m[int(a, 16)] = n
    return m


def symtab(m):
    d = m.data
    ncmds, = struct.unpack_from('<I', d, 16)
    off = 32
    sym = dys = None
    for _ in range(ncmds):
        cmd, size = struct.unpack_from('<II', d, off)
        if cmd == 2:
            sym = struct.unpack_from('<IIII', d, off + 8)
        if cmd == 0xB:
            dys = struct.unpack_from('<20I', d, off + 8)
        off += size
    symoff, nsyms, stroff, strsize = sym
    names = []
    for i in range(nsyms):
        strx, = struct.unpack_from('<I', d, symoff + 16 * i)
        e = d.index(b'\0', stroff + strx)
        names.append(d[stroff + strx:e].decode('utf8', 'replace'))
    indirectoff, nindirect = dys[12], dys[13]
    ind = struct.unpack_from('<%dI' % nindirect, d, indirectoff)
    return names, ind


def provider_addrs(want_sym):
    """address -> missing symbol name, from the iOS 27 providers' export tries (cache images reference
    their targets directly: ADRP+ADD/LDR to the address, no GOT)."""
    out = {}
    for p in ('/tmp/uikitseam/x27/UIKitCore', '/tmp/uikitseam/xo/QuartzCore', '/tmp/uikitseam/xo/CoreText',
              '/tmp/uikitseam/xo/UIFoundation'):
        for n, a in exports(p).items():
            if n in want_sym:
                out.setdefault(a, n)
    return out


def stub_names(want_sym):
    """stub island address -> symbol (from `ipsw dyld disass` listing of the stub region)."""
    out = {}
    cur = None
    for line in open('/tmp/uikitseam/stubs27b.txt'):
        line = line.rstrip('\n')
        if line.startswith('_') and line.endswith('_stub'):
            cur = line[:-5]
        elif line.startswith('0x') and cur is not None:
            if cur in want_sym:
                out[int(line.split(':')[0], 16)] = cur
            cur = None
    return out


def functions(path):
    p = subprocess.run(['nm', '-n', path], capture_output=True, text=True)
    addrs, names = [], []
    for line in p.stdout.splitlines():
        parts = line.split(None, 2)
        if len(parts) == 3 and parts[1] in ('t', 'T') and len(parts[0]) >= 8:
            addrs.append(int(parts[0], 16))
            names.append(parts[2])
    return addrs, names


def scan(path, selmap, want_sel, want_sym):
    m = Macho(path)
    paddr = provider_addrs(want_sym)
    stubs = stub_names(want_sym)
    addr, size, off = m.sects[('__TEXT', '__text')]
    words = np.frombuffer(m.data, dtype='<u4', count=size // 4, offset=off).tolist()
    sa, ss, so = m.sects[('*', '__objc_selrefs')]
    selslot = {}
    for i in range(ss // 8):
        v, = struct.unpack_from('<Q', m.data, so + 8 * i)
        n = selmap.get((v & 0xFFFFFFFF) + 0x180000000)
        if n is None:
            n = m.cstr(v & 0xFFFFFFFFF)
        selslot[sa + 8 * i] = n
    faddrs, fnames = functions(path)
    fset = set(faddrs)
    sel_x, sym_x = defaultdict(set), defaultdict(set)
    # sparse pre-pass: only pages that matter
    regs = {}
    cur_func = '?'
    for i, w in enumerate(words):
        pc = addr + 4 * i
        if pc in fset:
            regs = {}
            cur_func = fnames[bisect.bisect_right(faddrs, pc) - 1]
        if (w & 0x9F000000) == 0x90000000:  # ADRP
            rd = w & 31
            imm = (((w >> 5) & 0x7FFFF) << 2) | ((w >> 29) & 3)
            if imm & 0x100000:
                imm -= 0x200000
            page = (pc & ~0xFFF) + (imm << 12)
            regs[rd] = page
            continue
        if (w & 0xFFC00000) == 0xF9400000:  # LDR Xt, [Xn, #imm]
            rt, rn = w & 31, (w >> 5) & 31
            base = regs.get(rn)
            if base is not None:
                a = base + (((w >> 10) & 0xFFF) << 3)
                s = selslot.get(a)
                if s is not None and s in want_sel:
                    sel_x[s].add(cur_func)
                g = paddr.get(a)
                if g is not None:
                    sym_x[g].add(cur_func)
            if rt != rn:
                regs.pop(rt, None)
            continue
        if (w & 0xFF800000) == 0x91000000:  # ADD Xd, Xn, #imm
            rd, rn = w & 31, (w >> 5) & 31
            base = regs.get(rn)
            if base is not None:
                a = base + ((w >> 10) & 0xFFF)
                g = paddr.get(a)
                if g is not None:
                    sym_x[g].add(cur_func)
                s = selslot.get(a) or selmap.get(a)
                if s is not None and s in want_sel:
                    sel_x[s].add(cur_func)
                regs[rd] = a  # keep tracking: may be followed by ldr [rd]
            else:
                regs.pop(rd, None)
            continue
        # generic: drop register written by other ALU/load ops (ignore stores/branches roughly)
        top = w >> 24
        if top in (0xA9, 0x29, 0xB9, 0xF9, 0x39, 0x79, 0x38, 0xF8, 0xB8, 0x78) and not (w >> 22) & 1:
            continue  # stores
        if (w & 0xFC000000) == 0x94000000:  # BL
            imm = w & 0x3FFFFFF
            if imm & 0x2000000:
                imm -= 0x4000000
            g = stubs.get(pc + 4 * imm)
            if g is not None:
                sym_x[g].add(cur_func)
            continue
        if (w & 0xFC000000) == 0x14000000 or (w & 0xFE000000) in (0x34000000, 0x36000000):
            continue
        regs.pop(w & 31, None)
    return sel_x, sym_x


def main():
    selmap = load_selmap()
    gap = json.load(open(OUT / 'selectors.json'))
    want_sel = set(gap)
    want_sym = set()
    for lib in ('UIKit', 'QuartzCore', 'CoreText', 'UIFoundation'):
        for line in open(OUT / f'missing_{lib}.tsv'):
            want_sym.add(line.split('\t')[1])
    res = {'sel': {}, 'sym': {}}
    for img, p in IMAGES.items():
        s, y = scan(p, selmap, want_sel, want_sym)
        for k, v in s.items():
            res['sel'].setdefault(k, {})[img] = sorted(v)
        for k, v in y.items():
            res['sym'].setdefault(k, {})[img] = sorted(v)
        print(img, 'selectors with xrefs', len(s), 'symbols with xrefs', len(y))
    json.dump(res, open(OUT / 'xrefs.json', 'w'))


main()

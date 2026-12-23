#!/usr/bin/env python3
"""API-surface summary of functions inside UIKitCore 27 (no full decompilation).

For each exported Swift function whose demangled name matches a regex, report the selectors it sends, the
imported/exported symbols it touches (stub islands, UIKitCore exports, string literals) and the other UIKitCore
functions it calls.  This is how the seam design for UIHostingViewBase etc. was derived.

    python3 -P 06_summarize_funcs.py 'UIKit.UIHostingViewBase' > build/modern/uikitseam/summary_UIHostingViewBase.txt
Needs: /tmp/uikitseam/{x27/UIKitCore, sel27.txt, stubs27b.txt}
"""
import bisect
import re
import struct
import subprocess
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from machoobjc import Macho, exports  # noqa: E402

IMG = '/tmp/uikitseam/x27/UIKitCore'


def function_starts(m):
    d = m.data
    ncmds, = struct.unpack_from('<I', d, 16)
    off = 32
    for _ in range(ncmds):
        cmd, size = struct.unpack_from('<II', d, off)
        if cmd == 0x26:
            dataoff, datasize = struct.unpack_from('<II', d, off + 8)
            break
        off += size
    addr = m.segs[0][1]
    out = []
    o = dataoff
    end = dataoff + datasize
    while o < end:
        v = s = 0
        while True:
            b = d[o]
            o += 1
            v |= (b & 0x7F) << s
            s += 7
            if not b & 0x80:
                break
        if v == 0:
            break
        addr += v
        out.append(addr)
    return out


def load_selmap():
    m = {}
    for line in open('/tmp/uikitseam/sel27.txt'):
        a, _, n = line.rstrip('\n').partition(': ')
        if a.startswith('0x'):
            m[int(a, 16)] = n
    return m


def load_stubs():
    out = {}
    cur = None
    for line in open('/tmp/uikitseam/stubs27b.txt'):
        line = line.rstrip('\n')
        if line.startswith('_') and line.endswith('_stub'):
            cur = line[:-5]
        elif line.startswith('0x') and cur is not None:
            out[int(line.split(':')[0], 16)] = cur
            cur = None
    return out


def demangle_many(names):
    p = subprocess.run(['xcrun', 'swift-demangle', '--compact'], input='\n'.join(n[1:] if n.startswith('_$s') else n for n in names),
                       capture_output=True, text=True)
    return p.stdout.splitlines()


def main():
    pat = re.compile(sys.argv[1])
    m = Macho(IMG)
    ex = exports(IMG)
    a2n = {}
    for n, a in ex.items():
        a2n.setdefault(a, n)
    starts = function_starts(m)
    selmap = load_selmap()
    stubs = load_stubs()
    ta, ts, to = m.sects[('__TEXT', '__text')]
    words = np.frombuffer(m.data, dtype='<u4', count=ts // 4, offset=to).tolist()
    # cstrings
    ca, cs, co = m.sects[('__TEXT', '__cstring')]
    cdata = m.data[co:co + cs]
    names = [n for n in ex if n.startswith('_$s5UIKit') and not n.startswith('_$s5UIKit') is False]
    cand = sorted((a, n) for n, a in ex.items() if n.startswith('_$s') and ta <= a < ta + ts)
    dem = demangle_many([n for a, n in cand])
    sel = [(a, n, d) for (a, n), d in zip(cand, dem) if pat.search(d)]
    print('# %d functions match %r' % (len(sel), sys.argv[1]))
    for a, n, d in sel:
        k = bisect.bisect_right(starts, a)
        end = starts[k] if k < len(starts) else a + 4
        sels, syms, calls, strs = [], [], [], []
        regs = {}
        for pc in range(a, end, 4):
            w = words[(pc - ta) // 4]
            if (w & 0x9F000000) == 0x90000000:
                imm = (((w >> 5) & 0x7FFFF) << 2) | ((w >> 29) & 3)
                if imm & 0x100000:
                    imm -= 0x200000
                regs[w & 31] = (pc & ~0xFFF) + (imm << 12)
            elif (w & 0xFF800000) == 0x91000000 and ((w >> 5) & 31) in regs:
                t = regs[(w >> 5) & 31] + ((w >> 10) & 0xFFF)
                s = selmap.get(t)
                if s:
                    sels.append(s)
                elif t in a2n:
                    syms.append(a2n[t])
                elif ca <= t < ca + cs:
                    e = cdata.index(b'\0', t - ca)
                    strs.append(cdata[t - ca:e].decode('utf8', 'replace'))
            elif (w & 0xFFC00000) == 0xF9400000 and ((w >> 5) & 31) in regs:
                t = regs[(w >> 5) & 31] + (((w >> 10) & 0xFFF) << 3)
                if t in a2n:
                    syms.append(a2n[t])
            elif (w & 0xFC000000) == 0x94000000:
                imm = w & 0x3FFFFFF
                if imm & 0x2000000:
                    imm -= 0x4000000
                t = pc + 4 * imm
                if t in stubs:
                    calls.append(stubs[t])
                elif t in a2n:
                    calls.append(a2n[t])
        def uniq(x):
            seen, out = set(), []
            for i in x:
                if i not in seen:
                    seen.add(i)
                    out.append(i)
            return out
        print('\n## %s  [%#x, %d bytes]' % (d, a, end - a))
        if sels:
            print('  sel   :', ' '.join(uniq(sels)))
        if strs:
            print('  str   :', ' | '.join(uniq(strs))[:300])
        sy = [s for s in uniq(syms)]
        if sy:
            dd = demangle_many(sy)
            print('  syms  :', '; '.join(x[:90] for x in dd[:14]))
        cl = [c for c in uniq(calls) if not c.startswith(('_swift_', '_objc_retain', '_objc_release', '_objc_opt', '_$sS', '_swift'))]
        if cl:
            dd = demangle_many(cl)
            print('  calls :', '; '.join(x[:90] for x in dd[:20]))


main()

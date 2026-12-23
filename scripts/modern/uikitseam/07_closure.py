#!/usr/bin/env python3
"""Direct-call closure of selected Swift types inside UIKitCore 27, and what that closure touches that iOS 16 lacks.

Answers: "could the Swift `UIKit.UIHostingViewBase` & friends be carved out of UIKitCore 27 and relinked, or must
they be reimplemented?"  Follows BL/B targets inside __text (indirect calls via vtables/witnesses are NOT followed,
so the numbers are a lower bound).  Touch points: selectors (ADRP+ADD into the selector pool), stub-island calls
(imports from other images), exported-symbol address references.

    python3 -P 07_closure.py <label> '<regex on demangled root names>' [more regexes...]
Writes build/modern/uikitseam/closure_<label>.json
"""
import bisect
import json
import re
import struct
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from machoobjc import Macho, exports  # noqa: E402
import importlib.util  # noqa: E402

spec = importlib.util.spec_from_file_location('summ', str(Path(__file__).parent / '06_summarize_funcs.py'))
src = open(spec.origin).read().replace('\nmain()\n', '\n')
ns = {'__file__': spec.origin, '__name__': 'summ'}
exec(compile(src, spec.origin, 'exec'), ns)

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / 'build/modern/uikitseam'
IMG = ns['IMG']


def main():
    label = sys.argv[1]
    pats = [re.compile(p) for p in sys.argv[2:]]
    m = Macho(IMG)
    ex = exports(IMG)
    a2n = {}
    for n, a in ex.items():
        a2n.setdefault(a, n)
    starts = ns['function_starts'](m)
    selmap = ns['load_selmap']()
    stubs = ns['load_stubs']()
    ta, ts, to = m.sects[('__TEXT', '__text')]
    words = np.frombuffer(m.data, dtype='<u4', count=ts // 4, offset=to).tolist()
    cand = sorted((a, n) for n, a in ex.items() if n.startswith('_$s') and ta <= a < ta + ts)
    dem = ns['demangle_many']([n for a, n in cand])
    roots = [a for (a, n), d in zip(cand, dem) if any(p.search(d) for p in pats)]
    idx16 = json.load(open(OUT / 'objc_index_16.json'))
    all16 = set()
    for img in idx16.values():
        for c in img['classes'].values():
            all16 |= set(c['i']) | set(c['c'])
        for c in img['protocols'].values():
            all16 |= set(c['i']) | set(c['c'])
    todo = list(roots)
    seen = set()
    sels, imports, local_syms = {}, {}, {}
    nbytes = 0
    while todo:
        a = todo.pop()
        if a in seen:
            continue
        seen.add(a)
        k = bisect.bisect_right(starts, a) - 1
        fs = starts[k]
        end = starts[k + 1] if k + 1 < len(starts) else fs + 4
        a = fs
        nbytes += end - fs
        regs = {}
        for pc in range(fs, end, 4):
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
                    sels.setdefault(s, set()).add(fs)
                elif t in a2n:
                    local_syms.setdefault(a2n[t], set()).add(fs)
            elif (w & 0xFC000000) in (0x94000000, 0x14000000):
                imm = w & 0x3FFFFFF
                if imm & 0x2000000:
                    imm -= 0x4000000
                t = pc + 4 * imm
                if t in stubs:
                    imports.setdefault(stubs[t], set()).add(fs)
                elif ta <= t < ta + ts and t not in seen and (w & 0xFC000000) == 0x94000000 or (ta <= t < ta + ts and (w & 0xFC000000) == 0x14000000 and not (fs <= t < end)):
                    todo.append(t)
    miss_sel = sorted(s for s in sels if s not in all16)
    res = {'label': label, 'roots': len(roots), 'functions': len(seen), 'bytes': nbytes,
           'selectors': len(sels), 'selectors_all': sorted(sels), 'selectors_missing_on_16': miss_sel,
           'import_stubs': sorted(imports), 'exported_symbol_refs': sorted(local_syms)[:400], 'all_exported_refs': sorted(local_syms)}
    json.dump(res, open(OUT / f'closure_{label}.json', 'w'), indent=1)
    print(label, 'roots', len(roots), 'funcs', len(seen), 'bytes', nbytes, 'selectors', len(sels), 'missing16', len(miss_sel),
          'import stubs', len(imports), 'exported-sym refs', len(local_syms))


main()

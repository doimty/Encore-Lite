#!/usr/bin/env python3
"""Selectors SwiftUI/SwiftUICore 27 send (objc_selrefs) that iOS 16 lacks.

Inputs : /tmp/h27/x/{SwiftUI,SwiftUICore}                 (selrefs; values are cache offsets into the selector pool)
         /tmp/uikitseam/sel27.txt                         (ipsw dyld objc --sel <ios27 cache>: "0xADDR: name")
         build/modern/uikitseam/objc_index_{16,27}.json   (02_build_objc_index.py)
Output : build/modern/uikitseam/selectors.json, selectors_gap.tsv
Per selector:
  implementers27 : 27 classes (own or category) implementing it, in UIKitCore/UIFoundation/QuartzCore/Foundation/...
  gap_classes    : implementers27 that exist on 16 but whose 16 chain lacks it
  new_classes    : implementers27 that do not exist on 16 (class-level gap, handled by MissingClasses)
  ok_classes     : implementers27 whose 16 chain has it
  confidence     : high  (no 16 class anywhere implements it)
                   medium (16 implements it elsewhere; >=1 existing implementer lacks it)
"""
import json
import re
import struct
import sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(Path(__file__).parent))
from machoobjc import Macho  # noqa: E402

OUT = ROOT / 'build/modern/uikitseam'
IMAGES = {'SwiftUI': '/tmp/h27/x/SwiftUI', 'SwiftUICore': '/tmp/h27/x/SwiftUICore'}
SYSTEM_IMAGES = ['UIKitCore', 'UIFoundation', 'QuartzCore', 'Foundation', 'CoreFoundation',
                 'libobjc.A.dylib', 'CollectionViewCore', 'UIUtilities']
SELF_IMAGES = ['SwiftUI', 'SwiftUICore']


def load_selmap():
    m = {}
    for line in open('/tmp/uikitseam/sel27.txt'):
        a, _, n = line.rstrip('\n').partition(': ')
        if a.startswith('0x'):
            m[int(a, 16)] = n
    return m


def selrefs(path, selmap):
    mo = Macho(path)
    addr, size, off = mo.sects[('*', '__objc_selrefs')]
    out = []
    for i in range(size // 8):
        v, = struct.unpack_from('<Q', mo.data, off + i * 8)
        a = (v & 0xFFFFFFFF) + 0x180000000
        n = selmap.get(a)
        if n is None:
            # selector local to the image
            n = mo.cstr(v & 0xFFFFFFFFF)
        out.append(n)
    return out


def merged(index, images):
    cls = {}
    for img in images:
        for name, c in index.get(img, {}).get('classes', {}).items():
            e = cls.setdefault(name, {'super': None, 'i': set(), 'c': set(), 'image': img})
            if c['super']:
                e['super'] = c['super']
            e['i'].update(c['i'])
            e['c'].update(c['c'])
    protos = defaultdict(lambda: {'i': set(), 'c': set()})
    for img in images:
        for name, p in index.get(img, {}).get('protocols', {}).items():
            protos[name]['i'].update(p['i'])
            protos[name]['c'].update(p['c'])
    return cls, protos


def chain_has(cls, name, sel, meta=False):
    seen = 0
    key = 'c' if meta else 'i'
    while name and seen < 64:
        e = cls.get(name)
        if not e:
            return None  # chain broken (unknown class)
        if sel in e[key]:
            return True
        name = e['super']
        seen += 1
    return False


def main():
    selmap = load_selmap()
    refs = defaultdict(set)
    for img, p in IMAGES.items():
        for s in selrefs(p, selmap):
            if s:
                refs[s].add(img)
    idx16 = json.load(open(OUT / 'objc_index_16.json'))
    idx27 = json.load(open(OUT / 'objc_index_27.json'))
    c16, p16 = merged(idx16, SYSTEM_IMAGES)
    c27, p27 = merged(idx27, SYSTEM_IMAGES)
    self27, selfp27 = merged(idx27, SELF_IMAGES)
    # selector -> classes in 16 / 27
    any16 = set()
    for c in c16.values():
        any16 |= c['i'] | c['c']
    for p in p16.values():
        any16 |= p['i'] | p['c']
    any27 = defaultdict(list)  # sel -> [(class, meta)]
    for n, c in c27.items():
        for s in c['i']:
            any27[s].append((n, False))
        for s in c['c']:
            any27[s].append((n, True))
    proto27 = defaultdict(list)
    for n, p in p27.items():
        for s in p['i'] | p['c']:
            proto27[s].append(n)
    self_def = set()
    for c in self27.values():
        self_def |= c['i'] | c['c']

    res = {}
    for sel, imgs in refs.items():
        imps = any27.get(sel, [])
        gap, new, ok = [], [], []
        for n, meta in imps:
            if n not in c16:
                new.append(n)
                continue
            h = chain_has(c16, n, sel, meta)
            (ok if h else gap).append(n + (' (class)' if meta else ''))
        rec = {'importers': sorted(imgs), 'in16_anywhere': sel in any16,
               'implementers27': len(imps), 'gap_classes': sorted(set(gap)), 'new_classes': sorted(set(new)),
               'ok_classes': sorted(set(ok))[:10], 'ok_count': len(set(ok)),
               'protocols27': proto27.get(sel, [])[:6], 'self_defined': sel in self_def}
        if not rec['gap_classes'] and not rec['new_classes']:
            continue
        if sel not in any16:
            rec['confidence'] = 'high'
        elif rec['gap_classes']:
            rec['confidence'] = 'medium'
        else:
            continue  # only new classes implement it, 16 has it elsewhere -> not a UIKit selector gap
        res[sel] = rec
    json.dump(res, open(OUT / 'selectors.json', 'w'), indent=0, sort_keys=True)
    with open(OUT / 'selectors_gap.tsv', 'w') as f:
        for sel, r in sorted(res.items()):
            f.write('\t'.join([sel, r['confidence'], ','.join(r['importers']), str(r['ok_count']),
                               ' '.join(r['gap_classes'][:6]), ' '.join(r['new_classes'][:4]),
                               'self' if r['self_defined'] else '']) + '\n')
    hi = sum(1 for r in res.values() if r['confidence'] == 'high')
    print('selrefs total', len(refs), 'gap selectors', len(res), 'high', hi, 'medium', len(res) - hi)


main()

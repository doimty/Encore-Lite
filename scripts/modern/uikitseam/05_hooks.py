#!/usr/bin/env python3
"""Reverse direction: ObjC methods SwiftUI/SwiftUICore 27 *define* on subclasses of UIKit classes that override
(or implement) a hook only iOS 27 UIKit knows. iOS 16 UIKit never calls them, so the feature is silently inert
unless the seam drives the hook itself.

Output: build/modern/uikitseam/hooks.json  [{class, super, selector, kind, image}]
"""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(Path(__file__).parent))
OUT = ROOT / 'build/modern/uikitseam'
SYSTEM = ['UIKitCore', 'UIFoundation', 'QuartzCore', 'Foundation', 'CoreFoundation', 'libobjc.A.dylib',
          'CollectionViewCore', 'UIUtilities']


def merged(index, images):
    cls = {}
    for img in images:
        for name, c in index.get(img, {}).get('classes', {}).items():
            e = cls.setdefault(name, {'super': None, 'i': set(), 'c': set()})
            if c['super']:
                e['super'] = c['super']
            e['i'].update(c['i'])
            e['c'].update(c['c'])
    return cls


def chain_has(cls, name, sel, meta):
    key = 'c' if meta else 'i'
    n = 0
    while name and n < 64:
        e = cls.get(name)
        if not e:
            return None
        if sel in e[key]:
            return True
        name = e['super']
        n += 1
    return False


def main():
    i16 = json.load(open(OUT / 'objc_index_16.json'))
    i27 = json.load(open(OUT / 'objc_index_27.json'))
    c16 = merged(i16, SYSTEM)
    c27 = merged(i27, SYSTEM)
    own = merged(i27, ['SwiftUI', 'SwiftUICore'])
    rows = []
    for name, c in own.items():
        sup = c['super']
        if not sup or sup not in c27:
            continue
        for meta, key in ((False, 'i'), (True, 'c')):
            for sel in sorted(c[key]):
                in27 = chain_has(c27, sup, sel, meta)
                if not in27:
                    continue
                in16 = chain_has(c16, sup, sel, meta) if sup in c16 else None
                if in16 is True:
                    continue
                rows.append({'class': name, 'super': sup, 'selector': sel, 'meta': meta,
                             'super_in_16': sup in c16, 'in16': in16})
    json.dump(rows, open(OUT / 'hooks.json', 'w'), indent=1)
    print(len(rows), 'hook overrides missing on iOS 16')
    from collections import Counter
    for (s, k), v in Counter((r['super'], r['super_in_16']) for r in rows).most_common(40):
        print(v, s, 'exists16' if k else 'NEW-class')
    for r in rows[:0]:
        print(r)


main()

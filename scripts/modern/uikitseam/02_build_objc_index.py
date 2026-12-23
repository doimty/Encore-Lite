#!/usr/bin/env python3
"""Index ObjC classes/categories/protocols/methods from `ipsw class-dump --headers` output.

Input : /tmp/uikitseam/cd16/<image>/*.h  (iOS 16.7 cache)   and cd27/<image>/*.h (iOS 27 cache)
        produced with: ipsw class-dump <DSC> <image> --headers -o cdNN
Output: build/modern/uikitseam/objc_index_{16,27}.json
        {image: {"classes": {Name: {"super": S, "i": [sel], "c": [sel], "props": [name]}},
                 "protocols": {Name: {"i": [...], "c": [...]}}}}
Categories on a class are merged into that class's entry.
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / 'build/modern/uikitseam'
SRC = Path('/tmp/uikitseam')

IFACE = re.compile(r'^@interface\s+(\w+)\s*(?:\(\s*(\w*)\s*\))?\s*(?::\s*(\w+))?')
PROTO = re.compile(r'^@protocol\s+(\w+)\s*(?:<[^>]*>)?\s*$')


def strip_parens(s):
    """Replace every balanced (...) group with '()'."""
    out, depth = [], 0
    for ch in s:
        if ch == '(':
            if depth == 0:
                out.append('(')
            depth += 1
        elif ch == ')':
            depth -= 1
            if depth == 0:
                out.append(')')
        elif depth == 0:
            out.append(ch)
    return ''.join(out)


def selector_of(line):
    s = strip_parens(line[1:].strip().rstrip(';'))  # drop leading -/+
    s = s.replace('()', ' ', 1).strip()  # return type
    parts = re.findall(r'(\w*):', s)
    if parts:
        return ''.join(p + ':' for p in parts)
    m = re.match(r'(\w+)', s)
    return m.group(1) if m else None


def prop_of(line):
    m = re.match(r'@property\s*(\(([^)]*)\))?\s*(.*);', line)
    if not m:
        return None
    attrs = m.group(2) or ''
    decl = m.group(3)
    decl = re.sub(r'\s+', ' ', decl)
    name = re.search(r'(\w+)\s*(?:\[[^\]]*\])?\s*(?:NS_\w+\(.*\)\s*)?$', decl)
    # name is the last identifier; function-pointer/block names sit inside (^name)
    mb = re.search(r'\(\^(\w+)\)', decl)
    n = mb.group(1) if mb else (name.group(1) if name else None)
    if not n:
        return None
    getter = re.search(r'getter\s*=\s*(\w+)', attrs)
    setter = re.search(r'setter\s*=\s*(\w+:)', attrs)
    g = getter.group(1) if getter else n
    cls = 'class' in [a.strip() for a in attrs.split(',')]
    sels = [g]
    if 'readonly' not in attrs:
        sels.append(setter.group(1) if setter else 'set' + n[0].upper() + n[1:] + ':')
    return cls, sels, n


def parse_image(d):
    classes, protocols = {}, {}
    for h in sorted(d.glob('*.h')):
        cur = None
        kind = None
        for raw in h.read_text(errors='ignore').splitlines():
            line = raw.strip()
            if line.startswith('@interface'):
                m = IFACE.match(line)
                if m:
                    name, cat, sup = m.group(1), m.group(2), m.group(3)
                    cur = classes.setdefault(name, {'super': None, 'i': set(), 'c': set(), 'props': set(), 'cats': set()})
                    if sup:
                        cur['super'] = sup
                    if cat is not None:
                        cur['cats'].add(cat)
                    kind = 'class'
                continue
            if line.startswith('@protocol') and not line.endswith(';'):
                m = PROTO.match(line)
                if m:
                    cur = protocols.setdefault(m.group(1), {'i': set(), 'c': set()})
                    kind = 'proto'
                continue
            if line.startswith('@end'):
                cur, kind = None, None
                continue
            if cur is None:
                continue
            if line.startswith('- (') or line.startswith('+ ('):
                sel = selector_of(line)
                if sel:
                    cur['c' if line[0] == '+' else 'i'].add(sel)
            elif line.startswith('@property') and kind == 'class':
                p = prop_of(line)
                if p:
                    is_cls, sels, n = p
                    cur['c' if is_cls else 'i'].update(sels)
                    cur['props'].add(n)
            elif line.startswith('@property') and kind == 'proto':
                p = prop_of(line)
                if p:
                    cur['c' if p[0] else 'i'].update(p[1])
    return classes, protocols


def main():
    for ver in ('16', '27'):
        result = {}
        for d in sorted((SRC / f'cd{ver}').iterdir()):
            if not d.is_dir():
                continue
            classes, protocols = parse_image(d)
            result[d.name] = {
                'classes': {k: {'super': v['super'], 'i': sorted(v['i']), 'c': sorted(v['c']),
                                 'props': sorted(v['props']), 'cats': sorted(v['cats'])} for k, v in classes.items()},
                'protocols': {k: {'i': sorted(v['i']), 'c': sorted(v['c'])} for k, v in protocols.items()},
            }
            print(ver, d.name, len(classes), 'classes', len(protocols), 'protocols',
                  sum(len(v['i']) + len(v['c']) for v in classes.values()), 'methods')
        (OUT / f'objc_index_{ver}.json').write_text(json.dumps(result))


main()

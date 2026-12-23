#!/usr/bin/env python3
"""Diff the ObjC method sets of RenderBox 27 vs 16 from ipsw class-dump output.
Writes build/modern/rendering/rb_objc_diff.txt and prints a summary."""
import re, collections
from pathlib import Path
D = str(Path(__file__).resolve().parents[3]) + '/build/modern/rendering'

def parse(path):
    classes = collections.OrderedDict()
    for l in open(path):
        m = re.match(r'^([-+])\[(\S+) (\S+)\];', l)
        if m:
            classes.setdefault(m.group(2), set()).add(m.group(1) + m.group(3))
    for l in open(path):
        m = re.match(r'^@interface (\w+)', l)
        if m:
            classes.setdefault(m.group(1), set())
    return classes

a = parse(D + '/dumps/rb16.classdump.h')
b = parse(D + '/dumps/rb27.classdump.h')
out = []
tot_new = tot_rm = 0
for c in sorted(set(a) | set(b)):
    if c not in a:
        out.append('NEW CLASS %s (%d methods)' % (c, len(b[c])))
        tot_new += len(b[c]); continue
    if c not in b:
        out.append('REMOVED CLASS %s' % c); continue
    n = sorted(b[c] - a[c]); rm = sorted(a[c] - b[c])
    tot_new += len(n); tot_rm += len(rm)
    if n or rm:
        out.append('CLASS %s: +%d -%d' % (c, len(n), len(rm)))
        out += ['   + ' + x for x in n] + ['   - ' + x for x in rm]
open(D + '/rb_objc_diff.txt', 'w').write('\n'.join(out) + '\n')
print('classes 16:', len(a), ' 27:', len(b), ' methods added in shared classes+new:', tot_new, ' removed:', tot_rm)
print('\n'.join(x for x in out if x.startswith(('NEW', 'REMOVED', 'CLASS'))))

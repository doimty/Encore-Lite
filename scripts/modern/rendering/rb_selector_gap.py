#!/usr/bin/env python3
"""Selectors that RenderBox 27 references (selref table) which no iOS 16 image of the relevant set knows.
Inputs: build/modern/rendering/dumps/{sel16,sel27}/<Image>.txt (ipsw dyld objc sel -i), rb16/rb27 classdumps.
Output: build/modern/rendering/rb_selector_gap.txt"""
import re, os
from pathlib import Path
D = str(Path(__file__).resolve().parents[3]) + '/build/modern/rendering/dumps'
def load(p):
    return {l.strip() for l in open(p) if l.strip()} if os.path.exists(p) else set()
rb27 = load(D + '/sel27/RenderBox.txt')
u16 = set()
for f in os.listdir(D + '/sel16'):
    u16 |= load(D + '/sel16/' + f)
# selectors defined by RenderBox 27 itself (class-dump)
own = set()
for l in open(D + '/rb27.classdump.h'):
    m = re.match(r'^[-+]\[\S+ (\S+)\];', l)
    if m: own.add(m.group(1))
# iOS 16 RenderBox own selectors
own16 = set()
for l in open(D + '/rb16.classdump.h'):
    m = re.match(r'^[-+]\[\S+ (\S+)\];', l)
    if m: own16.add(m.group(1))
u16 |= own16
foreign = rb27 - own
gap = sorted(s for s in foreign if s not in u16)
m27 = load(D + '/sel27/Metal.txt'); q27 = load(D + '/sel27/QuartzCore.txt')
with open(os.path.dirname(D) + '/rb_selector_gap.txt', 'w') as f:
    for s in gap:
        f.write('%s\t%s\n' % (s, ','.join(n for n, S in (('Metal27', m27), ('QuartzCore27', q27)) if s in S)))
print('RB27 selrefs', len(rb27), 'own', len(rb27 & own), 'foreign', len(foreign), 'unknown to iOS16 sets', len(gap))
print('\n'.join('%-70s %s' % (s, ','.join(n for n, S in (('Metal27', m27), ('QC27', q27)) if s in S)) for s in gap))

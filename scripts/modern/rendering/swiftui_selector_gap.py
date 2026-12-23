#!/usr/bin/env python3
"""Selectors referenced by the iOS 27 SwiftUI family (SwiftUICore, DesignLibrary, Symbols, SFSymbols, RenderBox)
that exist only in iOS 27 QuartzCore / CoreUI / Metal selector tables and in no iOS 16 selector table collected.
(Weak test: a selector present somewhere in iOS 16 may still be missing on the receiving class.)
Inputs: build/modern/rendering/dumps/sel16, sel27 (ipsw dyld objc sel -i).  Output: swiftui_selector_gap.txt"""
import os
from pathlib import Path
D = str(Path(__file__).resolve().parents[3]) + '/build/modern/rendering/dumps'
def load(p):
    return {l.strip() for l in open(p) if l.strip()} if os.path.exists(p) else set()
u16 = set()
for f in os.listdir(D + '/sel16'):
    u16 |= load(D + '/sel16/' + f)
owners = {n: load('%s/sel27/%s.txt' % (D, n)) for n in ('QuartzCore', 'CoreUI', 'Metal')}
out = []
for img in ('SwiftUICore', 'DesignLibrary', 'Symbols', 'SFSymbols', 'RenderBox'):
    s = load('%s/sel27/%s.txt' % (D, img))
    for sel in sorted(s):
        if sel in u16:
            continue
        own = [n for n, S in owners.items() if sel in S]
        if own:
            out.append('%-14s %-9s %s' % (img, ','.join(own), sel))
open(os.path.dirname(D) + '/swiftui_selector_gap.txt', 'w').write('\n'.join(out) + '\n')
print('\n'.join(out))

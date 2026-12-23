#!/usr/bin/env python3
"""For SwiftUI / SwiftUICore / AttributeGraph (iOS 27 dumps in /tmp/h27/x), list imports per provider and
the ones missing on iOS 16 (rewrite_app.ios16_exports). Writes build/modern/rendering/swiftui_missing_by_provider.json
and swiftui_missing_<provider>.txt (demangled where Swift)."""
import json, os, re, subprocess, sys, collections
from pathlib import Path
ROOT = str(Path(__file__).resolve().parents[3])
sys.path.insert(0, ROOT + '/scripts')
import rewrite_app as r  # noqa: E402
OUT = ROOT + '/build/modern/rendering'
IMGS = ['SwiftUI', 'SwiftUICore', 'AttributeGraph']

def providers(path):
    """short name -> install path from LC_LOAD_DYLIB (also weak/reexport)"""
    d = {}
    for l in subprocess.run(['otool', '-L', path], capture_output=True, text=True).stdout.splitlines()[1:]:
        m = re.match(r'\s+(\S+) \(', l.strip() and l)
        if m:
            p = m.group(1)
            base = os.path.basename(p)
            d[base] = p
            d[re.sub(r'\.dylib$', '', base)] = p
    return d

res = collections.defaultdict(lambda: collections.defaultdict(set))   # prov -> sym -> {img}
paths = {}
for img in IMGS:
    f = '/tmp/h27/x/' + img
    pm = providers(f)
    paths.update(pm)
    for l in subprocess.run(['nm', '-m', '-u', f], capture_output=True, text=True).stdout.splitlines():
        m = re.search(r'external (\S+) \(from ([^)]+)\)', l)
        if m:
            res[m.group(2)][m.group(1)].add(img)

summary = {}
for prov, syms in sorted(res.items()):
    p = paths.get(prov)
    if not p:
        continue
    ex = r.ios16_exports(p)
    exists = os.path.isfile('/private/tmp/ios16_tbds/' + os.path.basename(p) + '.tbd')
    miss = sorted(s for s in syms if s not in ex)
    summary[prov] = {'path': p, 'tbd_present': exists, 'imports': len(syms), 'missing': len(miss)}
    if miss:
        dm = subprocess.run(['xcrun', 'swift-demangle'], input='\n'.join(miss), capture_output=True, text=True).stdout.splitlines()
        with open('%s/swiftui_missing_%s.txt' % (OUT, prov), 'w') as fh:
            for s, d in zip(miss, dm):
                fh.write('%s\t%s\t%s\n' % (s, ','.join(sorted(syms[s])), d if d != s else ''))
json.dump(summary, open(OUT + '/swiftui_missing_by_provider.json', 'w'), indent=1)
print('%-28s %-8s %7s %7s' % ('provider', 'tbd', 'imports', 'missing'))
for p, v in sorted(summary.items(), key=lambda kv: -kv[1]['missing']):
    print('%-28s %-8s %7d %7d' % (p, v['tbd_present'], v['imports'], v['missing']))

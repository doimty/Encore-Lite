#!/usr/bin/env python3
"""Step 1: exact list of Swift-runtime symbols the iOS 27 SwiftUI family and the rewritten apps import that
iOS 16 does not export and that EncoreApps16.dylib does not already provide.

Output: build/modern/swiftrt/missing.json
  { provider_leaf: { "symbols": {sym: {"sources": [...]}} , "lib_absent_on_ios16": bool } }
Sources: dump names (SwiftUI, SwiftUICore, AttributeGraph, ...) and app:<bundle id>.
"""
import json, os, re, subprocess, sys, glob, collections
from pathlib import Path
ROOT = str(Path(__file__).resolve().parents[3])
sys.path.insert(0, ROOT + '/scripts')
import rewrite_app as r          # noqa: E402

OUT = ROOT + '/build/modern/swiftrt'
DUMPS = sys.argv[1:] or ['/tmp/h27/x/SwiftUI', '/tmp/h27/x/SwiftUICore', '/tmp/h27/x/AttributeGraph']
COMPAT = ROOT + '/build/mobile/EncoreApps16.dylib'
os.makedirs(OUT, exist_ok=True)

def is_runtime_lib(leaf):
    # every /usr/lib/swift/libswift*.dylib image (leaf names as printed by nm / used by missing.json)
    return leaf.startswith('libswift')

compat = set(subprocess.check_output(['nm', '-gjU', COMPAT], text=True).splitlines())
# Overlay libraries Encore already builds for libraries iOS 16 lacks (Synchronization, Observation, Darwin split libs).
OVERLAYS = ['build/synchronization/libswiftSynchronization.dylib', 'build/observation/libswiftObservation.dylib',
            'build/swift-darwin/libswift_errno.dylib', 'build/swift-darwin/libswift_stdio.dylib']
overlay_exports = {}
for o in OVERLAYS:
    path = os.path.join(ROOT, o)
    if os.path.exists(path):
        overlay_exports[os.path.basename(path)[:-6]] = set(subprocess.check_output(['nm', '-gjU', path], text=True).split())
imports = collections.defaultdict(lambda: collections.defaultdict(set))   # leaf -> sym -> sources
pat = re.compile(r'\(undefined\) (?:weak )?external (\S+) \(from ([^)]+)\)')
for d in DUMPS:
    out = subprocess.check_output(['nm', '-m', '-u', d], text=True)
    name = os.path.basename(d)
    for line in out.splitlines():
        m = pat.search(line)
        if m and is_runtime_lib(m.group(2)):
            imports[m.group(2)][m.group(1)].add(name)
for f in glob.glob(ROOT + '/local/rewrite/*/missing.json'):
    app = f.split('/')[-2]
    for leaf, syms in json.load(open(f)).items():
        if is_runtime_lib(leaf):
            for s in syms:
                imports[leaf][s].add('app:' + app)

res = {}
stats = {}
for leaf, syms in sorted(imports.items()):
    tbd = r.ios16_exports('/usr/lib/swift/%s.dylib' % leaf)
    absent = not tbd
    ov = overlay_exports.get(leaf, set())
    miss = {s: sorted(src) for s, src in syms.items() if s not in tbd and s not in compat and s not in ov}
    covered = [s for s in syms if s not in tbd and (s in compat or s in ov)]
    res[leaf] = {'lib_absent_on_ios16': absent, 'total_imported': len(syms),
                 'present_on_ios16': sum(1 for s in syms if s in tbd),
                 'provided_by_compat': len(covered), 'missing': miss}
    stats[leaf] = (len(syms), res[leaf]['present_on_ios16'], len(covered), len(miss), absent)
json.dump(res, open(OUT + '/missing.json', 'w'), indent=1, sort_keys=True)
print('%-32s %8s %8s %8s %8s  absent16' % ('provider', 'imported', 'on-ios16', 'compat', 'MISSING'))
for k, v in stats.items():
    print('%-32s %8d %8d %8d %8d  %s' % ((k,) + v))
print('TOTAL missing', sum(v[3] for v in stats.values()))

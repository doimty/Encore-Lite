#!/usr/bin/env python3
"""Summarise app-imports.json (scan_apps.py): runtime symbols the decrypted apps import that iOS 16 lacks, minus what
EncoreApps16 / the existing overlay dylibs provide, and how they overlap the SwiftUI-family set from missing.json."""
import json, subprocess, sys, os, collections
from pathlib import Path
ROOT = str(Path(__file__).resolve().parents[3])
sys.path.insert(0, ROOT + '/scripts')
import rewrite_app as r
B = ROOT + '/build/modern/swiftrt'
apps = json.load(open(B + '/app-imports.json'))
compat = set(subprocess.check_output(['nm', '-gjU', ROOT + '/build/mobile/EncoreApps16.dylib'], text=True).split())
ov = set()
for o in ('build/synchronization/libswiftSynchronization.dylib', 'build/observation/libswiftObservation.dylib',
          'build/swift-darwin/libswift_errno.dylib', 'build/swift-darwin/libswift_stdio.dylib'):
    if os.path.exists(os.path.join(ROOT, o)): ov |= set(subprocess.check_output(['nm', '-gjU', os.path.join(ROOT, o)], text=True).split())
fam = {s for v in json.load(open(B + '/missing.json')).values() for s in v['missing']}
tot = collections.defaultdict(set); per = {}
for app, libs in apps.items():
    per[app] = collections.Counter()
    for leaf, syms in libs.items():
        tbd = r.ios16_exports('/usr/lib/swift/%s.dylib' % leaf)
        for s in syms:
            if s not in tbd and s not in compat and s not in ov:
                tot[leaf].add(s); per[app][leaf] += 1
print('%-34s %s' % ('app', 'unresolved runtime imports not covered by compat/overlays (by provider)'))
for a, c in sorted(per.items()): print('%-34s %s' % (a, dict(c)))
print()
SCOPE = {'libswiftCore', 'libswift_Concurrency', 'libswiftObservation', 'libswiftSynchronization', 'libswift_StringProcessing',
         'libswiftRegexBuilder', 'libswiftDistributed', 'libswift_Builtin_float', 'libswiftDarwin', 'libswift_signal',
         'libswiftCompatibilitySpan', 'libswift_math', 'libswift_time', 'libswiftsys_time', 'libswiftunistd'}
print('out of scope (framework overlays, not runtime/stdlib):', {l: len(v) for l, v in tot.items() if l not in SCOPE})
tot = {l: v for l, v in tot.items() if l in SCOPE}
allapp = {s for v in tot.values() for s in v}
print('distinct app-driven missing symbols:', len(allapp), '| also in SwiftUI-family set:', len(allapp & fam),
      '| app-only:', len(allapp - fam), '| family-only:', len(fam - allapp))
by = collections.Counter(l for l, v in tot.items() for _ in v)
print('by provider:', dict(by))
json.dump({l: sorted(v) for l, v in tot.items()}, open(B + '/app-missing.json', 'w'), indent=1)
os.makedirs(B + '/lists', exist_ok=True)
open(B + '/lists/app-only-runtime.txt', 'w').write(''.join('%s %s\n' % (l, s) for l, v in sorted(tot.items()) for s in sorted(v) if s not in fam))
dem = subprocess.run(['xcrun', 'swift-demangle', '--simplified'], input='\n'.join(sorted(allapp - fam)), capture_output=True, text=True).stdout.splitlines()
for d in dem[:80]: print('   app-only:', d[:110])

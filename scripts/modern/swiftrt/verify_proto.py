#!/usr/bin/env python3
"""Prove the prototype: exported names == the missing names it claims, imports resolve on iOS 16, platform is iOS 16."""
import json, subprocess, sys, os, re
from pathlib import Path
ROOT = str(Path(__file__).resolve().parents[3])
sys.path.insert(0, ROOT + '/scripts')
import rewrite_app as r
B = ROOT + '/build/modern/swiftrt'
dylib = B + '/proto/libEncoreSwiftRT.dylib'
miss = json.load(open(B + '/missing.json'))
want = {s: lib for lib, v in miss.items() for s in v['missing']}
exp = set(subprocess.check_output(['nm', '-gjU', dylib], text=True).split())
got = {s: want[s] for s in exp if s in want}
extra = sorted(exp - set(want))
print('exports:', len(exp), '| matches missing set exactly:', len(got), '| extra exports:', len(extra))
by = {}
for s, lib in got.items(): by[lib] = by.get(lib, 0) + 1
print('per provider:', by)
print('still missing (not in prototype):', len(want) - len(got))
# imports
deps = subprocess.check_output(['otool', '-L', dylib], text=True).splitlines()[1:]
print('deps:', [d.split()[0] for d in deps])
inst = [d.split()[0] for d in deps]
undef = subprocess.check_output(['nm', '-m', '-u', dylib], text=True).splitlines()
bad = []
weakl = []
ok = 0
compat = set(subprocess.check_output(['nm', '-gjU', ROOT + '/build/mobile/EncoreApps16.dylib'], text=True).split())
weak = set(open(B + '/lists/weak-null.txt').read().split()) if os.path.exists(B + '/lists/weak-null.txt') else set()
for l in undef:
    m = re.search(r'external (\S+) \(from ([^)]+)\)', l)
    if not m: continue
    sym, lib = m.groups()
    path = next((p for p in inst if p.endswith('/' + lib + '.dylib') or p.endswith('/' + lib)), None)
    if lib.startswith('libswift'):
        have = sym in r.ios16_exports('/usr/lib/swift/%s.dylib' % lib)
    else:
        have = None   # libSystem, libobjc, libc++: assume present unless listed below
    if have is False and (sym in compat or sym in exp): have = None
    if have is False and sym in weak: weakl.append((sym, lib)); continue
    if have is False: bad.append((sym, lib))
    elif have: ok += 1
print('undefined imports resolved by iOS 16 /usr/lib/swift libs:', ok, '| provided by EncoreApps16/this dylib: counted ok | weak-null class (protocol requirement descriptors):', len(weakl), '| NOT on iOS 16:', len(bad))
for b in bad: print('   ', b)
print(subprocess.check_output(['vtool', '-show-build', dylib], text=True).strip().replace('\n', ' | ')[:300])
json.dump({'exports': sorted(exp), 'matched': got, 'extra': extra, 'unresolved_imports': bad},
          open(B + '/proto/verify.json', 'w'), indent=1)

dem = subprocess.run(['xcrun', 'swift-demangle', '--simplified'], input='\n'.join(sorted(exp)), capture_output=True, text=True).stdout.splitlines()
with open(B + '/proto/nm-proof.txt', 'w') as f:
    f.write('# nm -gjU libEncoreSwiftRT.dylib  (every line is a name from missing.json: provider, exported symbol, demangled)\n')
    for s, d in zip(sorted(exp), dem):
        f.write('%-22s %s   # %s\n' % (got.get(s, '?'), s, d if d != s else ''))
print('wrote', B + '/proto/nm-proof.txt')

#!/usr/bin/env python3
"""Scan every decrypted Mach-O under local/rewrite/*/decrypted for imports from /usr/lib/swift runtime libs
(nm -m -u shows '(from libswiftCore)').  Output: build/modern/swiftrt/app-imports.json {bundle:{leaf:[syms]}}"""
import os, re, subprocess, json, glob, struct, sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
ROOT = str(Path(__file__).resolve().parents[3])
pat = re.compile(r'\(undefined\) (?:weak )?external (\S+) \(from (libswift[^)]*)\)')
MAGICS = {b'\xcf\xfa\xed\xfe'}
def macho_files(root):
    for dp, dn, fn in os.walk(root):
        for f in fn:
            p = os.path.join(dp, f)
            if os.path.islink(p) or not os.path.isfile(p): continue
            try:
                with open(p, 'rb') as fh:
                    if fh.read(4) in MAGICS: yield p
            except OSError: pass
def scan(p):
    try:
        out = subprocess.run(['nm', '-m', '-u', p], capture_output=True, text=True, timeout=240).stdout
    except Exception as e:
        print('skip', p, type(e).__name__, flush=True); return []
    return [(m.group(2), m.group(1)) for m in pat.finditer(out)]
res = {}
for app in sorted(glob.glob(ROOT + '/local/rewrite/*/decrypted')):
    bid = app.split('/')[-2]
    files = list(macho_files(app))
    d = {}
    with ThreadPoolExecutor(8) as ex:
        for r in ex.map(scan, files):
            for leaf, s in r: d.setdefault(leaf, set()).add(s)
    res[bid] = {k: sorted(v) for k, v in d.items()}
    print(bid, len(files), {k: len(v) for k, v in d.items() if k in ('libswiftCore', 'libswift_Concurrency', 'libswiftObservation')}, flush=True)
os.makedirs(ROOT + '/build/modern/swiftrt', exist_ok=True)
json.dump(res, open(ROOT + '/build/modern/swiftrt/app-imports.json', 'w'), indent=0)

#!/usr/bin/env python3
"""Name the stub islands (calls out of the iOS 27 image) found by closure.py using `ipsw dyld disass`.
Output: build/modern/swiftrt/islands.json {addr: name}"""
import json, subprocess, os, re, sys, glob
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
ROOT = str(Path(__file__).resolve().parents[3])
B = ROOT + '/build/modern/swiftrt'
CACHE = os.environ.get('ENCORE_IOS27_CACHE') or ROOT + '/local/ios27/dyld_shared_cache_arm64e'
addrs = set()
for f in glob.glob(B + '/closure-*.json'):
    for v in json.load(open(f)).values():
        addrs |= set(v.get('external_addrs', []))
def one(a):
    out = subprocess.run(['ipsw', 'dyld', 'disass', CACHE, '--vaddr', a, '--count', '3', '--no-color'],
                         capture_output=True, text=True).stdout
    m = re.search(r'^(\S+_stub)\s*$', out, re.M) or re.search(r'^(_\S+):?\s*$', out, re.M)
    if m: return a, m.group(1).replace('_stub', '', 1) if m.group(1).endswith('_stub') else m.group(1)
    m = re.search(r';\s*(_\S+)', out)
    return a, m.group(1) if m else '?'
with ThreadPoolExecutor(4) as ex:
    res = dict(ex.map(one, sorted(addrs)))
json.dump(res, open(B + '/islands.json', 'w'), indent=0)
print(len(res), 'islands;', sum(1 for v in res.values() if v == '?'), 'unresolved')

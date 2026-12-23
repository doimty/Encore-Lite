#!/usr/bin/env python3
"""Approach (A) feasibility: call/reference closure of missing symbols inside the iOS 27 images.

For every missing symbol that is code in the iOS 27 image (nm type T), disassemble the image once
(llvm-objdump), build a function table from the symbol table (the cache extraction keeps local symbols),
and follow direct bl/b edges and adrp+add/ldr data references.  A callee is

  ios16      : exported by the iOS 16 library of the same name (tbd) or by EncoreApps16 -> terminal, free
  new-export : global in iOS 27, not exported on iOS 16 -> must be harvested too (reported, recursed)
  local      : non-exported function/data in the iOS 27 image -> must be harvested too (recursed for code)
  external   : outside the image (stub island into libSystem/libobjc/libc++/other images) -> resolved by name
               with `ipsw dyld disass` when --resolve is given, otherwise counted.

Also counts arm64e-only instructions (everything but the hint-space pacibsp/autibsp, which are NOPs on A11)
that a harvest has to rewrite to plain arm64.

Usage: closure.py [libswiftCore|libswift_Concurrency|libswiftObservation|libswiftSynchronization ...]
Output: build/modern/swiftrt/closure-<lib>.json
"""
import bisect, collections, json, os, re, subprocess, sys
from pathlib import Path
ROOT = str(Path(__file__).resolve().parents[3])
sys.path.insert(0, ROOT + '/scripts')
import rewrite_app as r  # noqa: E402

BUILD = ROOT + '/build/modern/swiftrt'
IMG = BUILD + '/ios27'
compat = set(subprocess.check_output(['nm', '-gjU', ROOT + '/build/mobile/EncoreApps16.dylib'], text=True).split())

PAC_NONHINT = re.compile(r'^(retaa|retab|braa|brab|braaz|brabz|blraa|blrab|blraaz|blrabz|ldraa|ldrab|autia|autib|autda|autdb|'
                         r'pacia|pacib|pacda|pacdb|autiza|autizb|autdza|autdzb|paciza|pacizb|pacdza|pacdzb|xpaci|xpacd|'
                         r'eretaa|eretab|pacga)$')
HINT = re.compile(r'^(pacibsp|paciasp|autibsp|autiasp|pacia1716|pacib1716|autia1716|autib1716|xpaclri|paciaz|pacibz|autiaz|autibz)$')

def load_symbols(lib):
    out = subprocess.check_output(['nm', '-n', f'{IMG}/{lib}.dylib'], text=True).splitlines()
    syms = []
    for l in out:
        p = l.split(None, 2)
        if len(p) == 3 and re.fullmatch(r'[0-9a-f]{16}', p[0]):
            syms.append((int(p[0], 16), p[1], p[2]))
    return syms

def sections(lib):
    secs = []
    for l in subprocess.check_output(['xcrun', 'llvm-objdump', '-h', f'{IMG}/{lib}.dylib'], text=True).splitlines():
        p = l.split()
        if len(p) >= 5 and p[0].isdigit():
            secs.append((p[1], int(p[3], 16), int(p[2], 16), p[4]))
    return secs

def disassemble(lib):
    txt = subprocess.check_output(['xcrun', 'llvm-objdump', '-d', '--no-show-raw-insn', f'{IMG}/{lib}.dylib'], text=True,
                                  stderr=subprocess.DEVNULL)
    ins = {}
    for l in txt.splitlines():
        m = re.match(r'^\s*([0-9a-f]+):\s+(\S+)\s*(.*)$', l)
        if m:
            ins[int(m.group(1), 16)] = (m.group(2), m.group(3))
    return ins

def analyse(lib, roots_names, only_missing=True):
    syms = load_symbols(lib)
    secs = sections(lib)
    text = [(a, a + s) for n, a, s, t in secs if n in ('__text',)]
    lo, hi = text[0]
    funcs = [(a, n) for a, t, n in syms if t in 'Tt' and lo <= a < hi]
    faddr = [a for a, _ in funcs]
    fname = {a: n for a, n in funcs}
    data = [(a, n, t) for a, t, n in syms if t in 'SsDdBbA' and not (lo <= a < hi)]
    daddr = [a for a, _, _ in data]
    gsyms = {n for a, t, n in syms if t in 'TSDBA'}
    tbd = r.ios16_exports(f'/usr/lib/swift/{lib}.dylib')
    ins = disassemble(lib)
    addrs = sorted(ins)
    secrange = {n: (a, a + s) for n, a, s, t in secs}
    got_ranges = [secrange[n] for n in secrange if 'got' in n]

    def func_of(a):
        i = bisect.bisect_right(faddr, a) - 1
        return faddr[i] if i >= 0 else None

    def func_end(fa):
        i = bisect.bisect_right(faddr, fa)
        return faddr[i] if i < len(faddr) else hi

    def cls(name):
        if name in tbd:
            return 'ios16'
        if name in compat:
            return 'compat'
        return 'new-export' if name in gsyms else 'local'

    def scan(fa):
        end = func_end(fa)
        calls, drefs, pac, ext, nbytes = set(), set(), collections.Counter(), set(), end - fa
        adrp = {}
        a = fa
        while a < end:
            mn, ops = ins.get(a, (None, ''))
            if mn is None:
                a += 4
                continue
            if HINT.match(mn):
                pass
            elif PAC_NONHINT.match(mn):
                pac[mn] += 1
            if mn in ('bl', 'b'):
                m = re.match(r'(0x[0-9a-f]+)', ops)
                if m:
                    t = int(m.group(1), 16)
                    if lo <= t < hi:
                        ff = func_of(t)
                        if ff != fa:
                            calls.add(ff)
                    else:
                        ext.add(t)
            elif mn == 'adrp':
                m = re.match(r'(x\d+), (0x[0-9a-f]+)', ops)
                if m:
                    adrp[m.group(1)] = (int(m.group(2), 16), a)
            elif mn in ('add', 'ldr', 'ldrb', 'ldrh', 'ldrsw', 'str'):
                m = re.match(r'(?:x|w)\d+, (x\d+)(?:, #(0x[0-9a-f]+)|, \[(x\d+)(?:, #(0x[0-9a-f]+))?\])?', ops)
                m2 = re.match(r'\S+, \[(x\d+)(?:, #(-?0x[0-9a-f]+))?\]', ops)
                if mn == 'add':
                    m3 = re.match(r'(x\d+), (x\d+), #(0x[0-9a-f]+)$', ops)
                    if m3 and m3.group(2) in adrp and a - adrp[m3.group(2)][1] <= 16:
                        drefs.add(adrp[m3.group(2)][0] + int(m3.group(3), 16))
                elif m2 and m2.group(1) in adrp and a - adrp[m2.group(1)][1] <= 16:
                    drefs.add(adrp[m2.group(1)][0] + (int(m2.group(2), 16) if m2.group(2) else 0))
            a += 4
        return calls, drefs, pac, ext, nbytes

    cache = {}
    def info(fa):
        if fa not in cache:
            cache[fa] = scan(fa)
        return cache[fa]

    def data_sym(a):
        i = bisect.bisect_right(daddr, a) - 1
        if i < 0: return None
        da, n, t = data[i]
        return n if a - da < 0x4000 else None

    name2addr = {n: a for a, n in funcs}
    res = {}
    for root in roots_names:
        if root not in name2addr:
            res[root] = {'status': 'not-code-in-image'}
            continue
        seen, order, q = {name2addr[root]}, [], [name2addr[root]]
        pac, ext, newexp, locals_, ios16_callees, drefs_all, nbytes = collections.Counter(), set(), set(), set(), set(), set(), 0
        while q:
            fa = q.pop()
            calls, drefs, p, e, nb = info(fa)
            nbytes += nb
            pac.update(p)
            ext |= e
            for d in drefs:
                dn = data_sym(d)
                gotref = any(a <= d < b for a, b in got_ranges)
                drefs_all.add(('GOT' if gotref else (dn or '?')))
            for c in calls:
                if c in seen:
                    continue
                cn = fname[c]
                k = cls(cn)
                if k in ('ios16', 'compat'):
                    ios16_callees.add(cn)
                    continue
                seen.add(c)
                q.append(c)
                (newexp if k == 'new-export' else locals_).add(cn)
        dcls = collections.Counter()
        dnew = set()
        for dn in drefs_all:
            if dn == 'GOT': dcls['got'] += 1; continue
            if dn == '?': dcls['unnamed'] += 1; continue
            k = cls(dn)
            dcls[k] += 1
            if k != 'ios16' and k != 'compat': dnew.add(dn)
        res[root] = {'status': 'ok', 'functions': len(seen), 'bytes': nbytes,
                     'ios16_callees': len(ios16_callees), 'new_export_callees': sorted(newexp),
                     'local_callees': len(locals_), 'external_islands': len(ext), 'external_addrs': sorted(hex(x) for x in ext),
                     'data_refs': dict(dcls), 'data_refs_new': sorted(dnew)[:40],
                     'pac_nonhint': dict(pac)}
    return res

if __name__ == '__main__':
    miss = json.load(open(BUILD + '/missing.json'))
    libs = sys.argv[1:] or ['libswiftCore', 'libswift_Concurrency', 'libswiftObservation', 'libswiftSynchronization']
    for lib in libs:
        roots = sorted(miss.get(lib, {}).get('missing', {}))
        res = analyse(lib, roots)
        json.dump(res, open(f'{BUILD}/closure-{lib}.json', 'w'), indent=1)
        ok = [v for v in res.values() if v['status'] == 'ok']
        print(lib, 'roots', len(roots), 'code roots', len(ok),
              'self-contained(no new/local callee)', sum(1 for v in ok if not v['new_export_callees'] and not v['local_callees']))

#!/usr/bin/env python3
"""Approach (A) prototype: lift code out of the iOS 27 images as plain arm64 (no pointer authentication).

For each root symbol that closure.py found to be pure code (no data references), take the call closure inside the
iOS 27 image, disassemble it (llvm-objdump), rewrite the arm64e-only instructions in place (same size, so every
offset survives), turn branch targets into symbols/labels, and emit one assembly file.  Callees that iOS 16 exports
(or EncoreApps16 provides) stay undefined and bind at load; callees inside the closure are emitted as local functions.

arm64e -> arm64 rewrites (all 4-byte for 4-byte):
  retab/retaa                -> ret                  blraa/blrab Xn,Xm, blraaz/blrabz Xn -> blr Xn
  braa/brab Xn,Xm, braaz/brabz Xn -> br Xn           autia/autib/autda/autdb/autiza/.. Xd[,Xn] -> nop (pointer is unsigned)
  pacia/pacib/pacda/pacdb/paciza/.. Xd[,Xn] -> nop   xpaci/xpacd Xd -> nop
  pacibsp/paciasp/autibsp/autiasp stay (hint space: NOP on A11)
Anything else with pointer authentication (ldraa, retaasppc, pacga, ...) makes the root be skipped and is reported.

Usage: harvest.py [--lib libswiftCore] [--max N] [symbol ...]   (default: every pure-code missing root)
Output: build/modern/swiftrt/harvest/<lib>.s, <lib>.o, <lib>.json (per-root results)
"""
import argparse, bisect, json, os, re, subprocess, sys
from pathlib import Path
ROOT = str(Path(__file__).resolve().parents[3])
sys.path.insert(0, ROOT + '/scripts')
sys.path.insert(0, ROOT + '/scripts/modern/swiftrt')
import rewrite_app as r  # noqa: E402
import closure as C      # noqa: E402

REWRITE = [
    (re.compile(r'^(retaa|retab)$'), lambda ops: 'ret'),
    (re.compile(r'^(blraa|blrab)$'), lambda ops: 'blr ' + ops.split(',')[0].strip()),
    (re.compile(r'^(blraaz|blrabz)$'), lambda ops: 'blr ' + ops.strip()),
    (re.compile(r'^(braa|brab)$'), lambda ops: 'br ' + ops.split(',')[0].strip()),
    (re.compile(r'^(braaz|brabz)$'), lambda ops: 'br ' + ops.strip()),
    (re.compile(r'^(autia|autib|autda|autdb|autiza|autizb|autdza|autdzb|pacia|pacib|pacda|pacdb|paciza|pacizb|pacdza|pacdzb|xpaci|xpacd)$'),
     lambda ops: 'nop'),
]
UNSUPPORTED = re.compile(r'^(ldraa|ldrab|pacga|retaasppc|retabsppc|eretaa|eretab|autiasppc|autibsppc)$')

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--lib', default='libswiftCore')
    ap.add_argument('--max', type=int, default=0)
    ap.add_argument('roots', nargs='*')
    a = ap.parse_args()
    lib = a.lib
    B = ROOT + '/build/modern/swiftrt'
    out = B + '/harvest'
    os.makedirs(out, exist_ok=True)
    clo = json.load(open(f'{B}/closure-{lib}.json'))
    roots = a.roots or [s for s, v in sorted(clo.items())
                        if v['status'] == 'ok' and not v['data_refs'] and v['functions'] <= 40]
    if a.max: roots = roots[:a.max]
    islands = json.load(open(B + '/islands.json'))
    syms = C.load_symbols(lib)
    secs = C.sections(lib)
    lo, hi = [(ad, ad + s) for n, ad, s, t in secs if n == '__text'][0]
    funcs = [(ad, n) for ad, t, n in syms if t in 'Tt' and lo <= ad < hi]
    faddr = [f[0] for f in funcs]
    fname = dict(funcs)
    name2addr = {n: ad for ad, n in funcs}
    ins = C.disassemble(lib)
    tbd = r.ios16_exports(f'/usr/lib/swift/{lib}.dylib')

    def func_of(ad):
        i = bisect.bisect_right(faddr, ad) - 1
        return faddr[i]

    def fend(fa):
        i = bisect.bisect_right(faddr, fa)
        return faddr[i] if i < len(faddr) else hi

    def sym(fa):
        n = fname[fa]
        return n if n.startswith('_') else f'_encore_h_{fa:x}'

    emitted, report, order = {}, {}, []

    def emit(fa, why):
        """Return assembly text for one function or raise ValueError."""
        end = fend(fa)
        lines, calls = [], set()
        labels = {ad for ad in range(fa, end, 4)}
        for ad in range(fa, end, 4):
            mn, ops = ins[ad]
            if UNSUPPORTED.match(mn):
                raise ValueError(f'{fname[fa]}: unsupported PAC instruction {mn}')
            if mn in ('adrp', 'adr'):
                raise ValueError('data reference')
            for rx, fn in REWRITE:
                if rx.match(mn):
                    t = fn(ops)
                    mn, ops = (t.split(' ', 1) + [''])[:2] if ' ' in t else (t, '')
                    break
            # branch targets
            m = re.search(r'(0x[0-9a-f]+)( <[^>]*>)?$', ops.split(';')[0].strip()) if mn in (
                'b', 'bl', 'cbz', 'cbnz', 'tbz', 'tbnz') or mn.startswith('b.') else None
            if m:
                t = int(m.group(1), 16)
                if fa <= t < end:
                    ops = ops[:m.start()] + f'.L{fa:x}_{t:x}'
                elif lo <= t < hi:
                    tf = func_of(t)
                    if t != tf: raise ValueError('branch into the middle of another function')
                    cn = fname[tf]
                    if cn in tbd or cn in C.compat:
                        ops = ops[:m.start()] + cn
                    else:
                        calls.add(tf)
                        ops = ops[:m.start()] + sym(tf)
                else:
                    nm = islands.get(hex(t), '')
                    if not nm or nm.startswith(('__stub_', '_ptr.')): raise ValueError('unnamed external island call')
                    ops = ops[:m.start()] + nm
            ops = ops.split(';')[0].rstrip()
            lines.append((ad, f'{mn} {ops}'.rstrip()))
        targets = {int(m.group(1), 16) for _, l in lines for m in [re.search(r'\.L%x_([0-9a-f]+)' % fa, l)] if m}
        text = [f'.globl {sym(fa)}' if fname[fa] in why else f'.private_extern {sym(fa)}', '.p2align 2', f'{sym(fa)}:']
        for ad, l in lines:
            if ad in targets: text.append(f'.L{fa:x}_{ad:x}:')
            text.append('    ' + l)
        return '\n'.join(text) + '\n', calls

    asm = ['.arch armv8.3-a', '.text']
    ok, bad = [], {}
    for root in roots:
        if root not in name2addr:
            bad[root] = 'not code'
            continue
        try:
            seen, todo, chunks = set(), [name2addr[root]], []
            while todo:
                fa = todo.pop()
                if fa in seen: continue
                seen.add(fa)
                if fa in emitted:
                    continue
                txt, calls = emit(fa, {root})
                chunks.append((fa, txt))
                todo += list(calls)
            for fa, txt in chunks:
                emitted[fa] = txt
            ok.append(root)
        except ValueError as e:
            bad[root] = str(e)
    exported = {n for n in ok}
    for fa, txt in emitted.items():
        asm.append(txt.replace('.private_extern ' + sym(fa), ('.globl ' if fname[fa] in exported else '.private_extern ') + sym(fa))
                   if fname[fa] in exported else txt)
    # names exported by more than one root closure are emitted once; make every root global
    s = '\n'.join(asm)
    for n in exported:
        s = s.replace('.private_extern ' + n + '\n', '.globl ' + n + '\n')
    open(f'{out}/{lib}.s', 'w').write(s)
    subprocess.run(['clang', '-target', 'arm64-apple-ios16.0', '-c', f'{out}/{lib}.s', '-o', f'{out}/{lib}.o'], check=True)
    exp = set(subprocess.check_output(['nm', '-gjU', f'{out}/{lib}.o'], text=True).split())
    dis = subprocess.check_output(['xcrun', 'llvm-objdump', '-d', '--no-show-raw-insn', f'{out}/{lib}.o'], text=True)
    leftovers = sorted({m.group(1) for m in re.finditer(r'\t(ret[ab]\w*|bl?ra\w+|aut(?!ibsp|iasp)\w+|pac(?!ibsp|iasp)\w+|xpac\w+)\b', dis)})
    undefined = subprocess.check_output(['nm', '-u', f'{out}/{lib}.o'], text=True).split()
    off16 = [u for u in undefined if u not in tbd and u not in C.compat]
    res = {'roots_requested': len(roots), 'harvested': len(ok), 'skipped': bad, 'functions_emitted': len(emitted),
           'exports_match': sorted(set(ok) - exp), 'pac_leftovers': leftovers, 'undefined_not_on_ios16': off16,
           'harvested_roots': ok}
    json.dump(res, open(f'{out}/{lib}.json', 'w'), indent=1)
    print(f'{lib}: {len(ok)}/{len(roots)} roots harvested, {len(emitted)} functions, exports missing: {len(res["exports_match"])}, '
          f'PAC instructions left: {leftovers or "none"}, undefined not on iOS 16: {off16 or "none"}')
    for k, v in list(bad.items())[:8]: print('   skipped', k[:70], '-', v)

if __name__ == '__main__':
    main()

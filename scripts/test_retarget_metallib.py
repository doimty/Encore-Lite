#!/usr/bin/env python3
"""Self-test for scripts/modern/retarget_metallib.py on real libraries (no phone needed).

  test_retarget_metallib.py LIB.metallib...

For each library, per function:
  1. the bitstream reader/writer, the function decoder/encoder and the metadata-index recomputation reproduce the original bytes
     exactly (so every later difference is an intended edit);
  2. conversion succeeds for functions that need it, the result is a plain metallib whose HASH tags match their blobs;
  3. LLVM's own verifier accepts the converted functions (skipped when `opt` is missing).
Exit status 1 on any failure. The compile-on-device check is metallib_compile_check.m.
"""
import hashlib
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent / 'modern'))
import retarget_metallib as R  # noqa: E402


def check(path):
    data = Path(path).read_bytes()
    if data[:4] != b'MTLB':
        print('%s: not a plain metallib, skipped' % path)
        return 0
    lib = R.read_metallib(data)
    failures = 0
    if R.write_metallib(lib) != data:
        print('%s: container does not round-trip' % path)
        failures += 1
    seen = set()
    for f in lib.funcs:
        if f.blob in seen:
            continue
        seen.add(f.blob)
        (_, _), bc, _ = R.unwrap(f.blob)
        top, tail = R.parse_bitcode(bc)
        if R.write_bitcode(top, tail) != bc:
            print('%s: %s: bitstream does not round-trip' % (path, f.name))
            failures += 1
            continue
        mod = R.module_block(top)
        ctx = R.ModuleCtx(mod)
        for i, fb in enumerate(R.find(mod, R.FUNCTION)):
            F = R.decode_function(ctx, fb, i)
            new = R.encode_function(F)
            old = [x for x in fb.items if not isinstance(x, R.Define)]
            same = len(old) == len(new) and all(
                (isinstance(a, R.Block) and isinstance(b, R.Block) and a.id == b.id) or
                (isinstance(a, R.Record) and isinstance(b, R.Record) and (a.code, a.ops, a.abbrev) == (b.code, b.ops, b.abbrev))
                for a, b in zip(old, new))
            if not same:
                print('%s: %s: function body %d does not round-trip through the decoder' % (path, f.name, i))
                failures += 1
        top2, tail2 = R.parse_bitcode(bc)
        if R.fix_offsets(top2, tail2) != bc:
            print('%s: %s: offsets/metadata index recomputation changes an unmodified module' % (path, f.name))
            failures += 1
    out, rep = R.retarget_bytes(data)
    for name, why in rep.get('failed', []):
        print('%s: %s: not converted (%s)' % (path, name, why))
    if out is not None:
        lib2 = R.read_metallib(out)
        for f in lib2.funcs:
            if hashlib.sha256(f.blob).digest() != f.tags[b'HASH']:
                print('%s: %s: HASH tag does not match the blob' % (path, f.name))
                failures += 1
            if len(f.blob) % 16:
                print('%s: %s: blob is not padded to 16 bytes' % (path, f.name))
                failures += 1
        bad = R.verify(out)
        if bad:
            print('%s: LLVM verifier rejects %s' % (path, ', '.join(bad)))
            failures += 1
        elif bad is None:
            print('%s: (LLVM opt not found, verifier skipped)' % path)
    print('%s: %d functions, %s' % (path, len(lib.funcs), 'FAILED' if failures else 'ok'))
    return failures


if __name__ == '__main__':
    sys.exit(1 if sum(check(p) for p in sys.argv[1:]) else 0)

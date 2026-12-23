#!/usr/bin/env python3
"""Compare the C++ shader converter with scripts/modern/retarget_metallib.py on real libraries, byte for byte.

  parity_metallib.py [folder ...]     default: every .metallib under local/rewrite/*/decrypted
"""
import hashlib
import subprocess
import sys
import tempfile
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'scripts/modern'))
import retarget_metallib  # noqa: E402

TOOL = ROOT / 'build/tweak/host/encore-patch'


def compare(path):
    data = Path(path).read_bytes()
    want, report = retarget_metallib.retarget_bytes(data)
    with tempfile.TemporaryDirectory() as d:
        out = Path(d) / 'out'
        r = subprocess.run([str(TOOL), 'metallib', path, str(out)], capture_output=True, text=True)
        got = out.read_bytes() if out.exists() else None
    if want != got:
        at = next((i for i, (a, b) in enumerate(zip(want or b'', got or b'')) if a != b), None)
        return path, 'DIFFERENT (python %s, native %s, first at %s) %s' % (want and len(want), got and len(got), at, r.stdout[-300:] + r.stderr[-300:]), 0, 0
    return path, 'same' if want else 'same (nothing to convert)', len(report.get('converted', ())), len(report.get('failed', ()))


def main():
    roots = [Path(a) for a in sys.argv[1:]] or [ROOT / 'local/rewrite']
    seen, files = set(), []
    for root in roots:
        for p in sorted(root.rglob('*.metallib')):
            if not p.is_file() or (len(sys.argv) == 1 and '/decrypted/' not in str(p)):
                continue
            h = hashlib.sha256(p.read_bytes()).digest()
            if h not in seen:
                seen.add(h)
                files.append(str(p))
    bad = shaders = left = 0
    with ProcessPoolExecutor(6) as pool:
        for path, status, converted, failed in pool.map(compare, files):
            shaders += converted
            left += failed
            if not status.startswith('same'):
                bad += 1
                print(path[-90:], status)
    print('%d different libraries, %d shaders converted, %d left alone, %d mismatches' % (len(files), shaders, left, bad))
    return 1 if bad or not files else 0


if __name__ == '__main__':
    sys.exit(main())

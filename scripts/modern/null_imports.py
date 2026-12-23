#!/usr/bin/env python3
"""Imports of the ported images (or given binaries) that resolve to nothing on the phone.

  null_imports.py [files or directories ...]      (default: build/modern/out/encore27)

Candidates are imports not provided by the bound library's export stub (build/sdk131/ios16_tbds) or by the
compat/ported libraries; the phone's dlsym then confirms them. Every line is a call or data access that would
hit NULL.
"""
import json
import subprocess
import sys
from collections import defaultdict
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
sys.path.insert(0, str(ROOT / 'scripts'))
sys.path.insert(0, str(HERE))
import macho  # noqa: E402
import rewrite_app  # noqa: E402
from compat_gaps import exports, local_for, machos, COMPAT  # noqa: E402

PHONE = ROOT / 'local/takeover/phone'


def main():
    args = sys.argv[1:] or [str(ROOT / 'build/modern/out/encore27')]
    cache, candidates = {}, defaultdict(set)
    for f in machos(args):
        try:
            info = macho.parse_imports(f.read_bytes())
        except ValueError:
            continue
        for e in info['entries']:
            lib = e['libpath']
            if not lib or lib.startswith('@'):
                continue
            local = local_for(lib)
            if local:
                if local not in cache:
                    cache[local] = exports(local)
                if e['name'] in cache[local]:
                    continue
                # SwiftUI re-exports SwiftUICore
                if lib.endswith('/SwiftUI') and e['name'] in rewrite_app.ported_exports(lib):
                    continue
            elif e['name'] in rewrite_app.ios16_exports(lib):
                continue
            candidates[(lib, e['name'])].add(f.name)
    payload = ''.join('%s\t%s\n' % key for key in sorted(candidates) if not local_for(key[0]))
    out = subprocess.run([str(PHONE), '/usr/local/bin/encore-symbol-check'], input=payload.encode(),
                         capture_output=True).stdout.decode(errors='replace')
    absent = {tuple(l.split('\t', 1)) for l in out.splitlines() if '\t' in l and l.startswith('/')}
    gaps = sorted(k for k in candidates if local_for(k[0]) or k in absent)
    for lib, name in gaps:
        print('%s\t%s\t%s' % (lib.rsplit('/', 1)[-1], name, ','.join(sorted(candidates[(lib, name)]))[:80]))
    print('%d unresolved imports' % len(gaps), file=sys.stderr)


if __name__ == '__main__':
    main()

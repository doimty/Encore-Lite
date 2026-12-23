#!/usr/bin/env python3
"""Missing functions an app calls without checking for them first.

  crash_risk.py [bundle id ...] [--out FILE]      (default: every app under local/rewrite)

For each rewritten binary: imports that resolve to nothing on the phone (the libraries' exports, confirmed by the
phone's dlsym), split by how the ORIGINAL binary imported them. The compiler imports a symbol weakly when the code
must check for it (newer than the binary's minimum iOS) and strongly when it assumes it is there; a strong import
with nothing behind it is a call into NULL waiting to happen.

Apps on the ported SwiftUI and widget extensions are told `#available` is true up to their minimum (Availability.c),
so a weak import there can be reached too; those are listed as "checked" for a second look.
"""
import argparse
import json
import subprocess
import sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / 'scripts'))
sys.path.insert(0, str(ROOT / 'scripts/modern'))
import macho  # noqa: E402
import rewrite_app  # noqa: E402
from compat_gaps import exports, machos  # noqa: E402

PHONE = ROOT / 'local/takeover/phone'
LOCAL = {'/usr/lib/EncoreModern16.dylib': ROOT / 'build/modern/compat/EncoreModern16.dylib',
         '/usr/lib/EncoreApps16.dylib': ROOT / 'build/mobile/EncoreApps16.dylib',
         # Ours too, though installed beside Apple's overlays.
         '/usr/lib/swift/libswiftSynchronization.dylib': ROOT / 'build/synchronization/libswiftSynchronization.dylib'}


def provided(lib, cache):
    """Exports of a library we build, or None when the phone has to be asked."""
    path = LOCAL.get(lib)
    if lib.startswith('/usr/lib/encore27/'):
        path = ROOT / 'build/modern/out/encore27' / (Path(lib).stem + '.dylib')
    if path is None:
        return None
    if path not in cache:
        cache[path] = exports(path)
    return cache[path]


def imports(path):
    try:
        return macho.parse_imports(path.read_bytes())['entries']
    except (ValueError, KeyError):
        return []


def original_of(decrypted, rel):
    """The decrypted binary a rewritten one came from (widgets get copies of the app's frameworks)."""
    path = decrypted / rel
    if path.is_file():
        return path
    parts = Path(rel).parts
    if 'Frameworks' in parts:
        path = decrypted / Path(*parts[parts.index('Frameworks'):])
        if path.is_file():
            return path
    return None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('apps', nargs='*')
    ap.add_argument('--out', type=Path, default=ROOT / 'build/survey/crash-risk.json')
    a = ap.parse_args()
    apps = a.apps or sorted(p.name for p in (ROOT / 'local/rewrite').iterdir()
                            if (p / 'rewritten').is_dir() and (p / 'decrypted/Payload').is_dir())
    cache, found = {}, []                      # (app, binary, library, symbol, strong)
    for app in apps:
        work = ROOT / 'local/rewrite' / app
        rewritten = next((work / 'rewritten').glob('*.app'))
        decrypted = next((work / 'decrypted/Payload').glob('*.app'))
        for binary in machos([rewritten]):
            rel = str(binary.relative_to(rewritten))
            original = original_of(decrypted, rel)
            if original is None:
                continue
            was_weak = {e['name']: e['weak'] for e in imports(original)}
            for e in imports(binary):
                lib, name = e['libpath'], e['name']
                if not lib or lib.startswith('@') or name not in was_weak:
                    continue
                have = provided(lib, cache)
                if have is not None:
                    if name in have or (lib.endswith('/SwiftUI') and name in rewrite_app.ported_exports(lib)):
                        continue
                elif name in rewrite_app.ios16_exports(lib):
                    continue
                found.append((app, rel, lib, name, not was_weak[name], have is not None))
    # Ask the phone about the system libraries.
    ask = sorted({(lib, name) for _, _, lib, name, _, ours in found if not ours})
    out = subprocess.run([str(PHONE), '/usr/local/bin/encore-symbol-check'],
                         input=''.join('%s\t%s\n' % k for k in ask).encode(), capture_output=True).stdout.decode(errors='replace')
    absent = {tuple(l.split('\t', 1)) for l in out.splitlines() if l.startswith('/') and '\t' in l}
    if ask and not absent:
        raise SystemExit('the phone reported nothing absent: symbol check did not run')
    rows = [dict(app=app, binary=rel, library=lib, symbol=name, strong=strong)
            for app, rel, lib, name, strong, ours in found if ours or (lib, name) in absent]
    a.out.parent.mkdir(parents=True, exist_ok=True)
    a.out.write_text(json.dumps(rows, indent=1))
    strong = defaultdict(set)
    for r in rows:
        if r['strong']:
            strong[r['library']].add((r['symbol'], r['app']))
    for lib, pairs in sorted(strong.items(), key=lambda kv: -len({s for s, _ in kv[1]})):
        print('%5d  %-40s %s' % (len({s for s, _ in pairs}), lib.rsplit('/', 1)[-1],
                                 ', '.join(sorted({x.split('.')[-1] for _, x in pairs}))))
    print('%d unchecked (strong) symbols, %d checked (weak) symbols' % (
        len({(r['library'], r['symbol']) for r in rows if r['strong']}),
        len({(r['library'], r['symbol']) for r in rows if not r['strong']})))


if __name__ == '__main__':
    main()

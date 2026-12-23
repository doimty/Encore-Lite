#!/usr/bin/env python3
"""List imports bound to the EncoreModern compat library (or to /usr/lib/encore27 images) that the bound
library does not export. Such binds are weak and resolve to NULL at run time.

  compat_gaps.py [Mach-O files or directories ...]     (default: build/modern/out/encore27)
"""
import json
import re
import subprocess
import sys
from collections import defaultdict
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
sys.path.insert(0, str(ROOT / 'scripts'))
import macho  # noqa: E402
import rewrite_app  # noqa: E402

COMPAT = '/usr/lib/EncoreModern16.dylib'
COMPAT_LIB = ROOT / 'build/modern/compat/EncoreModern16.dylib'
PORTED = ROOT / 'build/modern/out/encore27'


def exports(path):
    if path.parent == PORTED:
        # Relinked images carry only an export trie; build_modern.py records it in the manifest.
        manifest = json.loads((ROOT / 'build/modern/manifest.json').read_text())['exports']
        for install, names in manifest.items():
            if Path(install).stem == path.stem:
                return set(names)
        return set()
    names = set(subprocess.run(['nm', '-gUj', str(path)], capture_output=True, text=True).stdout.split())
    # dyld also resolves a bind through the compat library's re-exported overlays.
    commands = subprocess.run(['otool', '-l', str(path)], capture_output=True, text=True).stdout
    for install in re.findall(r'cmd LC_REEXPORT_DYLIB\n\s+cmdsize \d+\n\s+name (\S+)', commands):
        names |= rewrite_app.ios16_exports(install)
    return names


def local_for(install):
    if install == COMPAT:
        return COMPAT_LIB
    if install.startswith('/usr/lib/encore27/'):
        return PORTED / (Path(install).stem + '.dylib')
    return None


def machos(args):
    for a in args:
        p = Path(a)
        files = sorted(x for x in p.rglob('*') if x.is_file()) if p.is_dir() else [p]
        for f in files:
            with open(f, 'rb') as fh:
                if fh.read(4) == b'\xcf\xfa\xed\xfe':
                    yield f


def main():
    args = sys.argv[1:] or [str(PORTED)]
    cache = {}
    gaps = defaultdict(set)
    for f in machos(args):
        try:
            info = macho.parse_imports(f.read_bytes())
        except ValueError:
            continue
        for e in info['entries']:
            lib = e['libpath']
            local = lib and local_for(lib)
            if not local:
                continue
            if local not in cache:
                cache[local] = exports(local)
            if e['name'] not in cache[local]:
                gaps[(lib, e['name'])].add(f.name)
    for (lib, name), users in sorted(gaps.items()):
        print('%-40s %-70s %s' % (Path(lib).name, name, ','.join(sorted(users))[:80]))
    print('%d missing' % len(gaps), file=sys.stderr)


if __name__ == '__main__':
    main()

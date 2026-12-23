#!/usr/bin/env python3
"""List undefined symbols of the seam object that neither iOS 16 nor the seam itself provides.

    check_undefined.py foundation_seam.o [more.o ...]

iOS 16 exports come from the same declarations rewrite_app.py uses (ENCORE_IOS16_TBDS, default /private/tmp/ios16_tbds).
Anything printed would be a NULL (weak) import at run time on the phone: either provide it in the seam or avoid
the construct that references it (typically an @inlinable / @_alwaysEmitIntoClient body of the iOS 27 SDK).
"""
import os
import re
import subprocess
import sys
from pathlib import Path

TBDS = Path(os.environ.get('ENCORE_IOS16_TBDS', str(Path(__file__).resolve().parent.parent.parent.parent / 'build/sdk131/ios16_tbds')))
LIBS = ['Foundation', 'CoreFoundation', 'libobjc.A.dylib', 'libSystem.B.dylib', 'libc++.1.dylib', 'libc++abi.dylib',
        'libsystem_c.dylib', 'libsystem_malloc.dylib', 'libsystem_kernel.dylib', 'libdispatch.dylib',
        'libsystem_pthread.dylib', 'libdyld.dylib']


def ios16_exports():
    symbols = set()
    names = [p for p in TBDS.glob('*.tbd') if p.name.startswith('libswift') or p.stem in LIBS or p.name[:-4] in LIBS]
    for p in names:
        symbols |= set(re.findall(r"[A-Za-z0-9_$.]+", p.read_text(errors='ignore')))
    return symbols


def main(paths):
    defined, undefined = set(), set()
    for p in paths:
        defined |= set(subprocess.check_output(['nm', '-gjU', p], text=True).split())
        undefined |= set(subprocess.check_output(['nm', '-gju', p], text=True).split())
    have = ios16_exports()
    root = Path(__file__).resolve().parents[3]
    # provided by the rest of EncoreModern16: the swift runtime back-deployment objects and the compat library itself
    rt = root / 'build/modern/swiftrt/proto/exported-symbols.txt'
    if rt.exists():
        have |= set(rt.read_text().split())
    compat = root / 'build/modern/compat/EncoreModern16.dylib'
    if compat.exists():
        have |= set(subprocess.check_output(['nm', '-gjU', str(compat)], text=True).split())
    missing = sorted(s for s in undefined - defined if s not in have and s.lstrip('_') not in have
                     and not s.startswith('__swift_FORCE_LOAD_') and not s.startswith('_objc_msgSend$') and not s.startswith('_objc_release_x')
                     and not s.startswith('_objc_retain') and not s.startswith('_swift_retain_x')
                     and not s.startswith('_swift_release_x') and not s.startswith('_swift_bridgeObjectRelease_x'))
    for s in missing:
        print(s)
    print(f'{len(missing)} undefined symbols not on iOS 16', file=sys.stderr)


if __name__ == '__main__':
    main(sys.argv[1:])

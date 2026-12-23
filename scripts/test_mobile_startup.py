#!/usr/bin/env python3
"""Link a local iOS test executable against the backport library. No app files are changed."""
from argparse import ArgumentParser
from hashlib import sha256
from pathlib import Path
import re
import subprocess as sp
import tempfile
from client_linkage import client_linkage

ROOT = Path(__file__).resolve().parents[1]
LIB = ROOT / 'build/mobile/EncoreApps16.dylib'
INSTALL = '/usr/lib/EncoreApps16.dylib'
ESSENTIAL = {'_$ss20__StaticArrayStorageCN', '_$s10AppIntents18LiveActivityIntentMp'}


def build(work, symbols, sdk):
    if not ESSENTIAL <= symbols or not all(re.fullmatch(r'_[a-zA-Z0-9_$.]+', s) for s in symbols):
        raise ValueError('Missing startup symbols or invalid import names')
    local = work / 'Startup.tbd'
    local.write_text("""--- !tapi-tbd
tbd-version: 4
targets: [ arm64-ios ]
install-name: '%s'
exports:
  - targets: [ arm64-ios ]
    symbols: [ %s ]
...
""" % (INSTALL, ',\n               '.join(sorted(symbols))))
    pointers = work / 'Pointers.s'
    pointers.write_text('.section __DATA_CONST,__const\n.p2align 3\n.globl _imports\n_imports:\n' +
                        ''.join(f'  .quad "{s}"\n' for s in sorted(symbols)))
    sdkroot = sp.check_output(['xcrun', '--show-sdk-path'], text=True).strip()
    arch = ['-target', 'arm64-apple-ios16.0', '-mcpu=apple-a11', '-isysroot', sdkroot]
    sp.run(['clang', *arch, '-Wall', '-Werror', '-Wno-incompatible-sysroot',
            '-O2', f'-DIMPORT_COUNT={len(symbols)}', '-c', ROOT / 'tests/mobile/Startup.c',
            '-o', work / 'Startup.o'], check=True)
    sp.run(['clang', *arch, '-Wno-incompatible-sysroot', '-c', pointers, '-o', work / 'Pointers.o'], check=True)
    program = work / 'Startup'
    deps = [sdk / (name + '.tbd') for name in ('libSystem.B.dylib', 'SwiftUI', 'UIKit', 'Foundation',
                                               'AppIntents', 'WidgetKit', 'PhotosUI', 'StoreKit', 'CoreSpotlight')]
    sp.run(['xcrun', 'ld', '-arch', 'arm64', '-platform_version', 'ios', '16.0', '16.0',
            work / 'Startup.o', work / 'Pointers.o', local, *deps, '-o', program], check=True)
    sp.run(['codesign', '-f', '-s', '-', program], check=True)
    sp.run(['codesign', '--verify', '--strict', program], check=True)
    imports = client_linkage(program)['entries']
    bound = {e['name'] for e in imports if e['libpath'] == INSTALL and not e['weak']}
    if bound != symbols:
        raise ValueError(f'Unexpected link result: {len(symbols ^ bound)} different imports')
    print(f'Verified {len(bound)} required two-level imports', flush=True)
    return program


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument('--symbols', type=Path, help='Optional reviewed list of SDK exports, one per line')
    parser.add_argument('--sdk', type=Path, default=Path('/private/tmp/ios16_tbds'))
    parser.add_argument('--phone', type=Path, help='Run through a device-checked USB helper')
    args = parser.parse_args()
    symbols = set(args.symbols.read_text().splitlines()) if args.symbols else ESSENTIAL
    with tempfile.TemporaryDirectory() as tmp:
        program = build(Path(tmp), symbols, args.sdk)
        if args.phone:
            libhash = sha256(LIB.read_bytes()).hexdigest()
            digest = sha256(program.read_bytes()).hexdigest()
            cmd = f"""set -eu
echo '{libhash}  {INSTALL}' | sha256sum -c -
f=$(mktemp /usr/local/bin/encore-startup.XXXXXXXX)
trap 'rm -f "$f"' EXIT
cat > "$f"
echo "{digest}  $f" | sha256sum -c -
chmod 755 "$f"
"$f" """
            sp.run([args.phone, cmd], input=program.read_bytes(), check=True)


if __name__ == '__main__':
    main()

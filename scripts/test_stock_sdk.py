#!/usr/bin/env python3
"""Check iOS dyld's two-level behavior with signed, locally built test libraries."""
from hashlib import sha256
import argparse
import os
from pathlib import Path
import re
import subprocess as sp
import tempfile
from client_linkage import client_linkage

ROOT = Path(__file__).resolve().parents[1]
SHARED = '/usr/lib/EncoreApps16.dylib'
FRAMEWORKS = '/System/Library/Frameworks'
# Fixture name, named SDK provider, symbol and actual iOS 16 implementation.
CASES = [
    ('libswiftCore', '/usr/lib/swift/libswiftCore.dylib', '_$ss20__StaticArrayStorageCN', SHARED),
    ('AppIntents', 'AppIntents', '_$s10AppIntents18LiveActivityIntentMp', SHARED),
    ('AppIntentsDiscoverable', 'AppIntents', '_$s10AppIntents0A6IntentPAAE14isDiscoverableSbvgZ', SHARED),
    ('Accessibility', 'Accessibility', '_$s13Accessibility01_A13NotificationsPAAE4postyyF', SHARED),
    ('UIKit', 'UIKit', '_OBJC_CLASS_$_UIUpdateActionPhase', SHARED),
    ('CoreGraphics', 'CoreGraphics', '_$s12CoreGraphics14CGPathFillRuleO7evenOddyA2CmFWC',
     '/usr/lib/swift/libswiftCoreGraphics.dylib'),
    ('UIKitNumeric', 'UIKit', '_$s5UIKit01_A23NumericRawRepresentablePAAE1poiyxx_0C5ValueQztFZ',
     '/usr/lib/swift/libswiftUIKit.dylib'),
]


def digest(p):
    return sha256(p.read_bytes()).hexdigest()


def declaration(path, provider, symbol):
    path.write_text(f"""--- !tapi-tbd
tbd-version: 4
targets: [ arm64-ios ]
install-name: '{provider}'
exports:
  - targets: [ arm64-ios ]
    symbols: [ '{symbol}' ]
...
""")


def build(work, declarations, shared):
    host = sp.check_output(['xcrun', '--show-sdk-path'], text=True).strip()
    ios = ['clang', '-target', 'arm64-apple-ios16.0', '-mcpu=apple-a11', '-isysroot', host,
           '-Wno-incompatible-sysroot', '-O2', '-Wall', '-Werror', '-c']
    link = ['xcrun', 'ld', '-arch', 'arm64', '-platform_version', 'ios', '16.0', '16.0', '-fixup_chains']
    system = declarations / 'libSystem.B.dylib.tbd'
    def call(*cmd):
        sp.run(cmd, cwd=work, check=True)
    call('codesign', '--verify', '--strict', shared)
    exports = set(sp.check_output(['nm', '-gjU', shared], text=True).splitlines())
    if not {s for _, _, s, source in CASES if source == SHARED} <= exports:
        raise ValueError('Required SDK definitions missing from shared library')
    call(*ios, ROOT / 'tests/sdk/Stock.c', '-o', 'Stock.o')
    call(*link, 'Stock.o', system, '-o', 'Stock')
    (work / 'empty.c').write_text('static const int anchor __attribute__((used)) = 0;\n')
    call(*ios, 'empty.c', '-o', 'empty.o')
    for name, sdk, symbol, source in CASES:
        path = sdk if sdk.startswith('/') else f'{FRAMEWORKS}/{sdk}.framework/{sdk}'
        facade = name + '-provider.dylib'
        provider = '@loader_path/' + facade
        # This new provider is only used by the positive control. Its install
        # name is relative and distinct from every system library.
        (work / 'exports').write_text(symbol + '\n')
        if source != SHARED and symbol not in (declarations / (Path(source).name + '.tbd')).read_text():
            raise ValueError(f'Expected {symbol} in {source}')
        declaration(work / 'shared.tbd', source, symbol)
        call(*link, '-dylib', '-install_name', provider, '-reexported_symbols_list', 'exports',
             'empty.o', 'shared.tbd', system, '-o', facade)
        for kind in ('required', 'weak', 'reexport'):
            expected = provider if kind == 'reexport' else path
            dest = f'{name}-{kind}.dylib'
            declaration(work / 'sdk.tbd', expected, symbol)
            weak = '.weak_reference ' + symbol + '\n' if kind == 'weak' else ''
            (work / 'ref.s').write_text('.section __DATA_CONST,__const\n.p2align 3\n' + weak +
                                        '.globl _sdkReference\n_sdkReference:\n.quad ' + symbol + '\n')
            call(*ios, 'ref.s', '-o', 'ref.o')
            call(*link, '-dylib', '-install_name', '@loader_path/' + dest,
                 'ref.o', 'sdk.tbd', system, '-o', dest)
            parsed = client_linkage(work / dest)
            entry = [(e['name'], e['libpath'], e['weak']) for e in parsed['entries']]
            if entry != [(symbol, expected, kind == 'weak')]:
                raise ValueError(f'Wrong two-level imports in {dest}: {entry}')
    artifacts = [work / 'Stock', *sorted(work.glob('*.dylib'))]
    for binary in artifacts:
        call('codesign', '-f', '-s', '-', binary)
        call('codesign', '--verify', '--strict', binary)
    print(f'Verified {3 * len(CASES)} two-level clients and {len(CASES)} isolated providers', flush=True)
    return artifacts


def device(helper, binaries, shared):
    temp = sp.check_output([helper, f"set -e; echo '{digest(shared)}  {SHARED}' | sha256sum -c - >&2; "
                             "mktemp -d /usr/local/bin/encore-stock.XXXXXXXX"], text=True).strip()
    if not re.fullmatch('/usr/local/bin/encore-stock[.][A-Za-z0-9]{8}', temp):
        raise RuntimeError('Invalid staging path')
    def phone(command, data=None):
        sp.run([helper, f"set -eu; cd '{temp}'; " + command], input=data, check=True)
    try:
        for binary in binaries:
            phone(f"cat > {binary.name}; echo '{digest(binary)}  {binary.name}' | sha256sum -c -; "
                  f"chmod 755 {binary.name}", binary.read_bytes())
        phone("./" + binaries[0].name)
    finally:
        phone('rm -f ' + ' '.join(b.name for b in binaries) + f"; rmdir '{temp}'")


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--sdk', type=Path, default=os.getenv('ENCORE_IOS16_TBDS', '/private/tmp/ios16_tbds'))
    parser.add_argument('--library', type=Path, default=ROOT / 'build/mobile/EncoreApps16.dylib')
    parser.add_argument('--phone', type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as staging:
        files = build(Path(staging), args.sdk.resolve(), args.library.resolve())
        if args.phone:
            device(args.phone, files, args.library)

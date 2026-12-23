"""Verify direct iOS 16 bindings in a fresh developer executable."""
import argparse
import os
from pathlib import Path
import subprocess as sp
import tempfile

from build_sdk_catalog import ROOT, provider_map, link_inputs, path_for
from client_linkage import client_linkage
from test_stock_sdk import CASES, device


def build(work, sdk, library):
    host = Path(sp.check_output(['xcrun', '--show-sdk-path'], text=True).strip())
    providers = provider_map(host, sdk, library)
    requests = set(providers)
    for _, module, symbol, expected in CASES:
        if not symbol.startswith('_$s'):
            continue
        pair = (module if module.startswith('/') else path_for(module), symbol)
        if providers.get(pair) != expected:
            raise ValueError(f'Wrong fallback for {pair}')

    for invalid in [(path_for('UIKit'), '_$s12CoreGraphics14CGPathFillRuleO7evenOddyA2CmFWC'),
                    (path_for('CoreGraphics'), '_$sMissing')]:
        try:
            link_inputs(providers, [invalid], work)
        except ValueError:
            continue
        raise ValueError(f'Accepted unsupported request {invalid}')
    inputs = link_inputs(providers, requests, work / 'inputs')
    expected = {symbol: providers[path, symbol] for path, symbol in requests}
    # Leave an existing system API with its native provider.
    expected['_CGPathCreateMutable'] = path_for('CoreGraphics')
    rows = sorted(expected.items())
    (work / 'refs.s').write_text('.section __DATA_CONST,__const\n.p2align 3\n.globl _refs\n_refs:\n' +
                                 ''.join(f'.quad "{symbol}"\n' for symbol, _ in rows))
    (work / 'checks.inc').write_text(''.join(f'{{"{path}", "{symbol[1:]}"}},\n' for symbol, path in rows))
    flags = ['clang', '-target', 'arm64-apple-ios16.0', '-isysroot', host,
             '-Wno-incompatible-sysroot', '-Wall', '-Werror', '-I.', '-c']
    sp.run([*flags, 'refs.s', ROOT / 'tests/sdk/Direct.c'], cwd=work, check=True)
    binary = work / 'Direct'
    sp.run(['xcrun', 'ld', '-arch', 'arm64', '-platform_version', 'ios', '16.0', '16.0',
            '-fixup_chains', 'Direct.o', 'refs.o', sdk / 'CoreGraphics.tbd', *inputs,
            sdk / 'libSystem.B.dylib.tbd', '-o', binary], cwd=work, check=True)
    actual = sorted((e['name'], e['libpath']) for e in client_linkage(binary)['entries']
                    if e['name'] in expected and not e['weak'])
    if actual != rows:
        raise ValueError(f'Incorrect required bindings: {set(rows) ^ set(actual)}')
    sp.run(['codesign', '-f', '-s', '-', binary], check=True)
    sp.run(['codesign', '--verify', '--strict', binary], check=True)
    print(f'{len(rows)} required imports verified', flush=True)
    return binary


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--sdk', type=Path, default=os.getenv('ENCORE_IOS16_TBDS', '/private/tmp/ios16_tbds'))
    parser.add_argument('--library', type=Path, default=ROOT / 'build/mobile/EncoreApps16.dylib')
    parser.add_argument('--phone', type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as staging:
        binary = build(Path(staging), args.sdk.resolve(), args.library.resolve())
        if args.phone:
            device(args.phone, [binary], args.library)

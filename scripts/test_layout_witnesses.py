"""Run isolated Swift layout witness checks on a connected iOS 16 phone."""
import argparse
import os
from pathlib import Path
import subprocess as sp
import tempfile

from test_stock_sdk import ROOT, device


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--sdk', type=Path, default=os.getenv('ENCORE_IOS16_TBDS', '/private/tmp/ios16_tbds'))
    parser.add_argument('--phone', type=Path, default=ROOT / 'local/takeover/phone')
    args = parser.parse_args()
    library = ROOT / 'build/modern/compat/EncoreModern16.dylib'
    host = sp.check_output(['xcrun', '--show-sdk-path'], text=True).strip()
    with tempfile.TemporaryDirectory() as work:
        binary = Path(work) / 'LayoutWitnesses'
        obj = binary.with_suffix('.o')
        sp.run(['clang', '-target', 'arm64-apple-ios16.0', '-isysroot', host,
                '-Wno-incompatible-sysroot', '-Wall', '-Werror', '-O2', '-c',
                ROOT / 'tests/modern/LayoutWitnesses.c', '-o', obj], check=True)
        sp.run(['xcrun', 'ld', '-arch', 'arm64', '-platform_version', 'ios', '16.0', '16.0',
                obj, args.sdk / 'libSystem.B.dylib.tbd', '-o', binary], check=True)
        sp.run(['codesign', '-fs', '-', binary], check=True)
        for path in [binary, library]:
            sp.run(['codesign', '--verify', '--strict', path], check=True)
        device(args.phone, [binary, library], ROOT / 'build/mobile/EncoreApps16.dylib')


if __name__ == '__main__':
    main()

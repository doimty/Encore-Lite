#!/usr/bin/env python3
"""Build the standalone UIKit sheet test and run it on the connected iOS 16 phone."""
import argparse
from pathlib import Path
import subprocess as sp
import tempfile

from apple_platform import target_platform
from test_swift_clients import ROOT, run


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--phone', type=Path, default=ROOT / 'local/takeover/phone')
    args = parser.parse_args()
    sdk = Path(sp.check_output(['xcrun', '--show-sdk-path'], text=True).strip())
    support = sdk / 'System/iOSSupport'
    with tempfile.TemporaryDirectory() as directory:
        binary = Path(directory) / 'hosting-sheet'
        sp.run(['clang', '-target', 'arm64-apple-ios16.0-macabi', '-isysroot', sdk,
                '-F', support / 'System/Library/Frameworks', '-I', support / 'usr/include',
                '-Wno-availability', '-Wno-unguarded-availability-new', '-fobjc-arc', '-fblocks',
                ROOT / 'tests/modern/HostingSheet.m', '-framework', 'UIKit', '-framework', 'Foundation',
                '-o', binary], check=True)
        target_platform(binary, device=True)
        sp.run(['codesign', '-fs', '-', binary], check=True)
        sp.run(['codesign', '--verify', '--strict', binary], check=True)
        # Standalone test includes the implementation and needs no runtime upload.
        run(args.phone, None, [binary], False)


if __name__ == '__main__':
    main()

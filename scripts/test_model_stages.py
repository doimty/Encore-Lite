#!/usr/bin/env python3
"""Build the Core Data migration test and run it on the connected iOS 16 phone."""
import argparse
from pathlib import Path
import subprocess as sp
import tempfile

from apple_platform import target_platform
from test_stock_sdk import ROOT, device
from client_linkage import client_linkage


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--phone', type=Path, default=ROOT / 'local/takeover/phone')
    args = parser.parse_args()
    sdk = Path(sp.check_output(['xcrun', '--show-sdk-path'], text=True).strip())
    support = sdk / 'System/iOSSupport'
    with tempfile.TemporaryDirectory() as directory:
        binary = Path(directory) / 'model-stages'
        library = Path(directory) / 'EncoreStages.dylib'
        common = ['clang', '-isysroot', sdk,
                  '-F', support / 'System/Library/Frameworks', '-I', support / 'usr/include',
                  '-Wno-availability', '-Wno-unguarded-availability-new', '-fobjc-arc', '-fblocks',
                  '-Wall', '-Werror']
        deps = ['-framework', 'CoreData', '-framework', 'Foundation']
        install = '@loader_path/' + library.name
        sp.run([*common, '-target', 'arm64-apple-ios16.0-macabi', '-dynamiclib', '-install_name', install, ROOT / 'shims/modern/coredata/Stages.m',
                *deps, '-o', library], check=True)
        # Compile the consumer with required iOS 17 references, then check their providers.
        sp.run([*common, '-target', 'arm64-apple-ios17.0-macabi', ROOT / 'tests/modern/Stages.m',
                library, *deps, '-o', binary], check=True)
        for path in (binary, library):
            target_platform(path, device=True)
            sp.run(['codesign', '-fs', '-', path], check=True)
            sp.run(['codesign', '--verify', '--strict', path], check=True)
        symbols = {entry['name'] for entry in client_linkage(binary)['entries']
                   if entry['libpath'] == install and not entry['weak']}
        required = {'_OBJC_CLASS_$_' + name for name in (
            'NSLightweightMigrationStage', 'NSCustomMigrationStage', 'NSStagedMigrationManager',
            'NSManagedObjectModelReference', 'NSMigrationStage')}
        required.add('_NSPersistentStoreStagedMigrationManagerOptionKey')
        if required - symbols:
            raise ValueError(f'Unexpected staged migration bindings: {required - symbols}')
        device(args.phone, [binary, library], ROOT / 'build/mobile/EncoreApps16.dylib')


if __name__ == '__main__':
    main()

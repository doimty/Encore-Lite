#!/usr/bin/env python3
"""Publish the shared Observation implementation at the SDK's standard library name."""
from hashlib import sha256
from pathlib import Path
import os
import subprocess as sp
import tempfile

from apple_platform import target_platform
from client_linkage import client_linkage

ROOT = Path(__file__).resolve().parents[1]
MOBILE = ROOT / 'build/mobile'
BACKPORT = 'EncoreApps16.dylib'
OVERLAY = 'libswiftObservation.dylib'
PROVIDER = '/usr/lib/swift/' + OVERLAY
OUTPUT = ROOT / 'build/observation'
SDK = Path(os.environ.get('ENCORE_IOS16_TBDS', str(Path(__file__).resolve().parent.parent / 'build/sdk131/ios16_tbds'))).resolve()


def run(*args):
    sp.run(args, check=True)


def read(*args):
    return sp.check_output(args, text=True).strip()


def build(work):
    sdk = read('xcrun', '--show-sdk-path')
    shared = MOBILE / BACKPORT
    run('codesign', '--verify', '--strict', shared)
    exports = read('nm', '-gjU', shared).splitlines()
    names = sorted(s for s in exports if s.startswith('_$s11Observation'))
    if '_$s11Observation10ObservableMp' not in names or '_$s11Observation0A9RegistrarVMa' not in names:
        raise ValueError('Shared build lacks Observation metadata')
    symbols = work / 'exports.txt'
    symbols.write_text(''.join(name + '\n' for name in names))
    obj = work / 'anchor.o'
    run('clang', '-target', 'arm64-apple-ios16.0', '-O2', '-nostdinc', '-c',
        ROOT / 'shims/observation/Anchor.c', '-o', obj)
    lib = work / OVERLAY
    run('xcrun', 'ld', '-dylib', '-arch', 'arm64', '-platform_version', 'ios', '16.0', '16.0',
        '-install_name', PROVIDER, '-compatibility_version', '1.0', '-current_version', '1.0',
        '-reexported_symbols_list', symbols, obj, shared, SDK / 'libSystem.B.dylib.tbd', '-o', lib)
    test = work / 'tracking'
    run('swiftc', '-sdk', sdk, '-target-cpu', 'apple-a11', '-target', 'arm64-apple-ios17.0-macabi',
        '-parse-as-library', '-no-stdlib-rpath', '-O', '-whole-module-optimization', '-Xfrontend',
        '-disable-concrete-type-metadata-mangled-name-accessors', ROOT / 'tests/observation/Client.swift',
        '-o', test)
    catalyst = '/System/iOSSupport' + PROVIDER
    if catalyst in read('otool', '-L', test):
        run('install_name_tool', '-change', catalyst, PROVIDER, test)
    target_platform(test, device=True, preserve_minimum=True)
    imports = client_linkage(test)
    requested = {e['name'] for e in imports['entries'] if e['libpath'] == PROVIDER and not e['weak']}
    if not requested or requested.difference(names) or '/usr/lib/' + BACKPORT in imports['ord_libs']:
        raise ValueError(f'Wrong client linkage, missing {requested.difference(names)}')
    for path in (lib, test):
        run('codesign', '-f', '-s', '-', path)
        run('codesign', '--verify', '--strict', path)
    provided = {line.split()[1] for line in read('dyld_info', '-exports', lib).splitlines()
                if '[re-export]' in line and 'from EncoreApps16' in line}
    if provided != set(names):
        raise ValueError(f'Unexpected exports, difference {provided ^ set(names)}')
    print(f'{len(provided)} Observation re-exports, {len(requested)} direct client imports')
    for path in (lib, test, symbols):
        print(sha256(path.read_bytes()).hexdigest(), path.name)
        path.replace(OUTPUT / path.name)


if __name__ == '__main__':
    OUTPUT.mkdir(exist_ok=True, parents=True)
    with tempfile.TemporaryDirectory(dir=OUTPUT) as directory:
        build(Path(directory))

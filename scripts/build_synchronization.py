#!/usr/bin/env python3
"""Build the iOS 16 Synchronization library and independent iOS 18 clients."""
from hashlib import sha256
from pathlib import Path
import shutil
import subprocess
import tempfile

from apple_platform import target_platform


ROOT = Path(__file__).resolve().parents[1]
SOURCES = ROOT / 'shims/synchronization'
TESTS = ROOT / 'tests/synchronization'
OUTPUT = ROOT / 'build/synchronization'
NAME = 'libswiftSynchronization.dylib'
INSTALL = '/usr/lib/swift/' + NAME
CATALYST = '/System/iOSSupport' + INSTALL


def read(*args):
    return subprocess.check_output(args, text=True).strip()


def run(*args):
    subprocess.run(args, check=True)


def validate(path, expected):
    target_platform(path, device=True, preserve_minimum=True)
    run('codesign', '-f', '-s', '-', path)
    run('codesign', '--verify', '--strict', path)
    deps = [line.strip().split()[0] for line in read('otool', '-L', path).splitlines()[1:]]
    if deps[0] != expected or any('/iOSSupport/' in dep for dep in deps):
        raise ValueError(f'Unexpected dependencies for {path}: {deps}')
    if path.name == NAME:
        # No indirect dependency on a particular app's compatibility library.
        if set(deps[1:]) != {'/usr/lib/libSystem.B.dylib', '/usr/lib/swift/libswiftCore.dylib',
                             '/usr/lib/swift/libswiftDarwin.dylib'}:
            raise ValueError(deps)
        exports = set(read('nm', '-gjU', path).splitlines())
        for group in ('mutex', 'atomic'):
            required = set((SOURCES / f'{group}-exports.txt').read_text().splitlines())
            if required - exports:
                raise ValueError(f'Missing {group} symbols: {sorted(required - exports)}')
            print(f'{group} exports verified: {len(required)} of {len(required)}')


def build(work):
    sdk = read('xcrun', '--show-sdk-path')
    swift = ['swiftc', '-sdk', sdk, '-target-cpu', 'apple-a11', '-no-stdlib-rpath']
    compile_flags = ['-O', '-whole-module-optimization', '-parse-as-library', '-emit-object']
    lib_flags = [*swift, '-target', 'arm64-apple-ios16.0-macabi', '-module-name', 'Synchronization']
    test_flags = [*swift, '-target', 'arm64-apple-ios18.0-macabi']
    lib = work / NAME
    run(*lib_flags, *compile_flags, '-enable-library-evolution', '-enable-experimental-feature',
        'StaticExclusiveOnly', '-enable-experimental-feature', 'RawLayout', '-enable-experimental-feature', 'BuiltinModule',
        *sorted(SOURCES.glob('*.swift')), ROOT / 'shims/missing/runtime/AtomicInt.swift', '-o', work / 'lib.o')
    run(*lib_flags, '-emit-library', work / 'lib.o', '-Xlinker', '-install_name',
        '-Xlinker', CATALYST, '-o', lib)
    # Use only the SDK module to compile this client. The A11 lacks LDAPR.
    run(*test_flags, *compile_flags, '-Xfrontend', '-disable-concrete-type-metadata-mangled-name-accessors',
        TESTS / 'Client.swift', '-o', work / 'client.o')
    run('clang', '-isysroot', sdk, '-target', 'arm64-apple-ios18.0-macabi', '-mcpu=apple-a11',
        '-Wall', '-Werror', '-O2', '-c', TESTS / 'Runner.c', '-o', work / 'runner.o')
    test = work / 'test-sync'
    run(*test_flags, work / 'client.o', work / 'runner.o', lib, '-o', test)
    # Only the test clients differ. Both exercise identical library bytes.
    deployed = work / 'test-installed'
    shutil.copy2(test, deployed)
    for path, dest in [(test, '@loader_path/' + NAME), (deployed, INSTALL)]:
        run('install_name_tool', '-change', CATALYST, dest, path)
        validate(path, dest)
    run('install_name_tool', '-id', INSTALL, lib)
    validate(lib, INSTALL)
    for path in (lib, test, deployed):
        print(sha256(path.read_bytes()).hexdigest(), path.name)
        path.replace(OUTPUT / path.name)


if __name__ == '__main__':
    OUTPUT.mkdir(exist_ok=True, parents=True)
    with tempfile.TemporaryDirectory(dir=OUTPUT) as folder:
        build(Path(folder))

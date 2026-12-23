#!/usr/bin/env python3
"""Build the shared plug-in and optional standalone test apps. Never deploy."""
import argparse
import hashlib
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import tempfile

from apple_platform import target_platform

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / 'shims/uikit'
TESTS = ROOT / 'tests/uikit'
OUTPUT = ROOT / 'build/uikit'
NAME = 'EncoreUIKit16'
SYSTEM = {
    '/usr/lib/libobjc.A.dylib', '/usr/lib/libSystem.B.dylib',
    *(f'/System/Library/Frameworks/{f}.framework/{f}'
      for f in ('UIKit', 'Foundation', 'CoreFoundation', 'CoreGraphics', 'QuartzCore')),
}


def run(*args, **kw):
    subprocess.run(args, check=True, **kw)


def read(*args):
    return subprocess.check_output(args, text=True)


def compile_ios(source, dest, version, flags):
    native = subprocess.run(['xcrun', '--sdk', 'iphoneos', '--show-sdk-path'],
                            capture_output=True, text=True)
    swift = source.suffix == '.swift'
    target = f'arm64-apple-ios{version}'
    if native.returncode == 0:
        sdk = Path(native.stdout.strip())
        objc_headers = headers = []
    else:
        sdk = Path(read('xcrun', '--show-sdk-path').strip())
        ios = sdk / 'System/iOSSupport'
        frameworks = ios / 'System/Library/Frameworks'
        objc_headers = ['-iframework', frameworks, '-isystem', ios / 'usr/include']
        headers = ['-F', frameworks, '-I', ios / 'usr/include'] if swift else objc_headers
        target += '-macabi'
    if swift:
        # Emit direct metadata accessors so this test isolates UIKit calls from
        # the new Swift runtime entry point for mangled generic type names.
        entry = dest.parents[2] / 'main.o'
        run('xcrun', 'clang', '-target', target, '-isysroot', sdk, *objc_headers, '-O2', '-fobjc-arc', '-c',
            TESTS / 'main.m', '-o', entry)
        run('xcrun', 'swiftc', '-target', target, '-sdk', sdk, *headers, '-O', '-parse-as-library',
            '-Xfrontend', '-disable-concrete-type-metadata-mangled-name-accessors',
            '-Xfrontend', '-disable-autolink-framework', '-Xfrontend', 'AppKit',
            '-Xlinker', '-dead_strip_dylibs', source, entry, '-o', dest)
    else:
        run('xcrun', 'clang', '-target', target, '-isysroot', sdk, *headers, '-Wall', '-Werror',
            '-O2', '-fblocks', '-fvisibility=hidden', *flags, source, '-framework', 'Foundation',
            '-framework', 'UIKit', '-framework', 'QuartzCore', '-framework', 'CoreGraphics', '-o', dest)
    if native.returncode:
        # Command Line Tools only. Normalize our own output before signing.
        target_platform(dest, device=True, preserve_minimum=True)
    commands = read('otool', '-l', dest)
    if not re.search(rf'platform\s+(?:2|IOS)\s+minos\s+{re.escape(version)}\s', commands):
        raise ValueError(f'Wrong platform or deployment target for {dest}')
    libraries = {line.split(' (compatibility version')[0].strip()
                 for line in read('otool', '-L', dest).splitlines()[1:]}
    if dest.suffix == '.dylib':
        libraries.remove(f'@rpath/{NAME}.dylib')
        if read('nm', '-gjU', dest).strip():
            raise ValueError('Unexpected exported symbols in plug-in')
        imports = set(read('nm', '-ju', dest).splitlines())
        forbidden = {'_class_replaceMethod', '_method_setImplementation', '_method_exchangeImplementations',
                     '_dlopen', '_dlsym', '_MSHookFunction', '_MSHookMessageEx'}
        if '_class_addMethod' not in imports or imports & forbidden:
            raise ValueError('Plug-in must only register absent methods')
    if swift:
        libraries = {lib for lib in libraries if not re.fullmatch(r'/usr/lib/swift/libswift\w+\.dylib', lib)}
    if libraries - SYSTEM:
        raise ValueError(f'Unexpected dependencies in {dest}: {libraries - SYSTEM}')


def sign(path):
    run('codesign', '-f', '-s', '-', path)
    run('codesign', '--verify', '--strict', path)


def make_probe(work, version, *, update_build=None):
    swift = version == '17.5'
    name = 'EncoreNotes' if swift else f'EncoreProbe{version}'
    bundle_id = 'org.encorelite.notes' if swift else f'org.encorelite.probe{version}'
    if update_build is not None:
        name = 'EncoreUpgradeCheck'
        bundle_id = 'org.encorelite.upgradecheck'
    minimum = version if swift else f'{version}.0'
    package = work / name
    app = package / 'Payload' / (name + '.app')
    app.mkdir(parents=True)
    info = dict(CFBundleExecutable=name, CFBundleIdentifier=bundle_id, CFBundleName=name,
                CFBundleDisplayName=f'Probe {version}', CFBundlePackageType='APPL',
                CFBundleInfoDictionaryVersion='6.0', CFBundleVersion='1',
                CFBundleShortVersionString='1.0', CFBundleSupportedPlatforms=['iPhoneOS'],
                MinimumOSVersion=minimum, LSRequiresIPhoneOS=True, UIDeviceFamily=[1, 2],
                UIFileSharingEnabled=True, UILaunchScreen={})
    if update_build is not None:
        info.update(CFBundleVersion=str(update_build), CFBundleShortVersionString=f'1.{update_build}')
    (app / 'Info.plist').write_bytes(plistlib.dumps(info))
    if swift:
        compile_ios(TESTS / 'Notes.swift', app / name, minimum, [])
    else:
        compile_ios(TESTS / 'Probe.m', app / name, minimum,
                    ['-fobjc-arc', f'-DPROBE_MINIMUM={version}', '-Wno-unguarded-availability-new'])
    sign(app)
    run('zip', '-qr', work / (name + '.ipa'), 'Payload', cwd=package)
    return bundle_id


def build(probes):
    OUTPUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=OUTPUT) as folder:
        work = Path(folder)
        run('clang', '-Wall', '-Werror', TESTS / 'Eligibility.c', '-o', work / 'test-policy')
        run(work / 'test-policy')
        run('clang', '-Wall', '-Werror', TESTS / 'Registration.m', '-lobjc', '-o', work / 'test-registration')
        run(work / 'test-registration')
        plugin = work / (NAME + '.dylib')
        compile_ios(SOURCE / (NAME + '.m'), plugin, '16.0',
                    ['-dynamiclib', '-install_name', '@rpath/' + plugin.name])
        sign(plugin)
        config = NAME + '.plist'
        shutil.copyfile(SOURCE / config, work / config)
        run('plutil', '-lint', work / config)
        if probes:
            ids = [make_probe(work, v) for v in (16, 17, 18)]
            # Neither of these later installs is listed in the scoped filter.
            make_probe(work, '17.5')
            make_probe(work, 26)
            (work / 'probes.plist').write_bytes(plistlib.dumps({'Filter': {'Bundles': ids}}))
        print(hashlib.sha256(plugin.read_bytes()).hexdigest(), plugin.name)
        for out in work.iterdir():
            if out.is_file():
                out.replace(OUTPUT / out.name)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--probes', action='store_true', help='Package the device test apps')
    build(parser.parse_args().probes)

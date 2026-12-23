#!/usr/bin/env python3
"""Build a read-only dyld4 unit test, never a system loader or an installer.

Use verified Apple source releases. Headers, test binaries and copied source
stay under build/. The test fixture contains references and no program code.
"""
import argparse
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor
import hashlib
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess as sp
import tarfile
import tempfile

from build_sdk_catalog import provider_map, generate
from macho import parse_imports

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'build/dyld'
TEST = ROOT / 'tests/sdk/AppleResolve.cpp'
POLICY = ROOT / 'shims/sdk'
# Tags from Apple's distribution-macOS macos-135 source manifest.
RELEASES = {
    'dyld': ('1066.10', 'ef526cfa01be737ca62f630c3b946c89f99c33f91565ab086ed64f9176fbccb6'),
    'Libc': ('1534.100.14', 'eeb3c39d17638f060bb3734331ad72fc465ef21adedd49d8235c54996dca4ffe'),
    'libplatform': ('292.120.1.0.1', 'fed5ef3aed061edda294439931c85201c4ab273b81ba38b297ee9bd002b036ff'),
    'AvailabilityVersions': ('121', '06c8ee904e503709bd6872a9438dec7c63dd06940fe13fb74e8ef42a420d7346'),
    'xnu': ('8796.141.3', 'f08bfe045a1fb552a6cbf7450feae6a35dd003e9979edf71ea77d1a836c8dc99'),
}


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def sources(work, download):
    result = {}
    for project, (version, digest) in RELEASES.items():
        tag = f'{project}-{version}'
        archive = OUT / (project + '.tgz')
        if not archive.exists() and download:
            url = f'https://codeload.github.com/apple-oss-distributions/{project}/tar.gz/refs/tags/{tag}'
            temp = work / archive.name
            sp.run(['curl', '-fsSL', '--max-time', '180', '--retry', '2', url, '-o', temp], check=True)
            if sha(temp) != digest:
                raise ValueError(f'Unexpected download for {tag}')
            temp.replace(archive)
        if not archive.is_file() or sha(archive) != digest:
            raise ValueError(f'Expected verified {archive}. Use --download to fetch missing sources.')
        base = f'{project}-{tag}'
        with tarfile.open(archive) as package:
            # Only regular files in the release. No symlinks or device entries.
            for info in package:
                if not info.isfile() or not info.name.startswith(base + '/'):
                    continue
                if project == 'xnu' and not info.name.startswith((base + '/bsd/sys/', base + '/libkern/')):
                    continue
                package.extract(info, work, filter='data')
        result[project] = work / base
    return result


def prepare(work, src):
    dyld = src['dyld']
    inc = work / 'include'
    for subdir in ('sys', 'System/sys', 'mach-o', 'dyld', 'os'):
        (inc / subdir).mkdir(parents=True, exist_ok=True)
    headers = src['xnu'] / 'bsd/sys'
    for path in headers.glob('kdebug*.h'):
        shutil.copyfile(path, inc / 'sys' / path.name)
    for name in ('reason.h', 'fsgetpath.h'):
        shutil.copyfile(headers / name, inc / 'System/sys' / name)
    shutil.copyfile(src['Libc'] / 'darwin/libc_private.h', inc / 'libc_private.h')
    shutil.copyfile(src['Libc'] / 'stdlib/FreeBSD/atexit.h', inc / 'System/atexit.h')
    for origin, dest in ((dyld / 'include', 'mach-o/dyld_priv.h'), (src['libplatform'] / 'private', 'os/lock_private.h')):
        (inc / dest).write_text(re.sub(r', bridgeos\([0-9.]+\)', '', (origin / dest).read_text()))
    av = src['AvailabilityVersions']
    for tool, output in [('build_version_map.rb', 'VersionMap.h'), ('print_dyld_os_versions.rb', 'for_dyld_priv.inc')]:
        with (inc / 'dyld' / output).open('wb') as stream:
            sp.run(['ruby', av / tool, './availability.pl'], cwd=av, stdout=stream, check=True)
    # Apple's unit-test value. No prebuilt loader sets are read or written.
    (inc / 'PrebuiltLoader_version.h').write_text('#define PREBUILTLOADER_VERSION 0x0\n')
    # These two files use private digest headers. Use the same hashes via
    # CommonCrypto in the unit build. No signing or validation path is invoked.
    for name in ('MachOFile.cpp', 'MachOLoaded.cpp'):
        path = dyld / 'common' / name
        source = path.read_text()
        source = re.sub(r'extern "C" \{\n(?:  #include <corecrypto/[^>]+>\n){3}\}\n',
                        '#include <CommonCrypto/CommonDigest.h>\n', source)
        source = re.sub(r'CCSHA(256|384)_OUTPUT_SIZE', r'CC_SHA\1_DIGEST_LENGTH', source)
        for alg, output in [('1', 'cdHash'), ('256', 'digest'), ('384', 'digest')]:
            pattern = (r'const struct ccdigest_info\* di = ccsha' + alg +
                       r'_di\(\);.*?ccdigest_di_clear\(di, tempBuf\);')
            source = re.sub(pattern, f'CC_SHA{alg}(cd, cdLength, {output});', source, flags=re.S)
        if 'corecrypto/' in source or 'ccdigest_' in source:
            raise ValueError(f'Unexpected crypto dependency in {name}')
        path.write_text(source)
    filemgr = dyld / 'common/FileManager.cpp'
    filemgr.write_text(filemgr.read_text().replace('#include <System/sys/fsgetpath.h>',
                                                   '#define PRIVATE 1\n#include <System/sys/fsgetpath.h>\n#undef PRIVATE'))
    sp.run(['patch', '-p1', '-F0', '-i', POLICY / 'SDK16.patch'], cwd=dyld, check=True)
    return inc


def fixture(work, catalog, old):
    # Every import has a positive two-level library ordinal. Check the actual
    # chained-fixup table after linking instead of inferring it from the inputs.
    names = defaultdict(list)
    for provider, name in catalog:
        names[provider].append(name)
    decls = []
    for i, (path, syms) in enumerate(names.items()):
        decl = work / f'provider{i}.tbd'
        decl.write_text("--- !tapi-tbd\ntbd-version: 4\ntargets: [ arm64-ios ]\n"
                        f"install-name: '{path}'\nexports:\n  - targets: [ arm64-ios ]\n"
                        "    symbols: [ " + ',\n               '.join(syms) + " ]\n...\n")
        decls.append(decl)
    if len({s for _, s in catalog}) != len(catalog):
        raise ValueError('Duplicate symbol needs independent provider fixtures')
    asm = work / 'references.s'
    asm.write_text('.section __DATA_CONST,__const\n.p2align 3\n.globl _anchors\n_anchors:\n' +
                   ''.join(f'.quad "{s}"\n' for _, s in catalog))
    obj = work / 'references.o'
    sp.run(['clang', '-target', 'arm64-apple-ios18.0', '-c', '-nostdinc', '-Wno-incompatible-sysroot', asm, '-o', obj], check=True)
    data = work / 'fixture.dylib'
    sp.run(['xcrun', 'ld', '-dylib', '-arch', 'arm64', '-platform_version', 'ios', '18.0', '18.0',
            '-install_name', '@rpath/Fixture.framework/Fixture', '-fixup_chains', '-o', data, obj,
            *decls, old / 'libSystem.B.dylib.tbd'], check=True)
    contents = data.read_bytes()
    entries = parse_imports(contents)['entries']
    if len(entries) != len(catalog) or sorted((e['libpath'], e['name']) for e in entries if not e['weak']) != catalog:
        raise ValueError('Incorrect provider bindings in the test fixture')
    # forEachBindTarget expects VM layout. The embedded file must be usable
    # directly as read-only data without executing, mapping or rebasing it.
    offset = 32
    for _ in range(struct.unpack_from('<I', contents, 16)[0]):
        command, size = struct.unpack_from('<II', contents, offset)
        if command == 0x19:
            addr, _, fileoff, length = struct.unpack_from('<4Q', contents, offset + 24)
            if addr != fileoff or length > len(contents) - fileoff:
                raise ValueError('Fixture has incompatible segment offsets')
        offset += size
    return data


def build(work, args):
    host = Path(sp.check_output(['xcrun', '--show-sdk-path'], text=True).strip())
    old = args.sdk.resolve()
    providers = provider_map(host, old, args.library.resolve())
    catalog = sorted(providers)
    generate(providers, work)
    src = sources(work, args.download)
    inc = prepare(work, src)
    # Include the one ABI companion with an existing Foundation export.
    bridge = ('/System/Library/Frameworks/Foundation.framework/Foundation',
              '_$sSa10FoundationE19_bridgeToObjectiveCSo7NSArrayCyF')
    reference = fixture(work, sorted([*catalog, bridge]), old)
    dyld = src['dyld']
    flags = ['clang++', '-std=c++20', '-O2', '-fblocks', '-fno-exceptions', '-fno-rtti',
             '-DBUILDING_UNIT_TESTS=1', '-DDYLD_VERSION=1066.10', '-DENCORE_SDK16=1',
             '-I', inc, '-Ilibdyld', '-Icommon', '-Idyld', '-Ilsl', '-idirafter', 'include',
             '-Icache-builder', '-Icache_builder', '-I', src['libplatform'] / 'private',
             '-idirafter', src['xnu'] / 'libkern', '-I', POLICY, '-I', work,
             '-target', 'arm64-apple-ios16.0', '-mcpu=apple-a11', '-isysroot', host,
             '-Wno-incompatible-sysroot', '-Wno-vla-cxx-extension', '-Wno-explicit-specialization-storage-class']
    sources_to_build = [TEST]
    for part, units in {
        'dyld': 'Loader DyldProcessConfig DyldRuntimeState DyldDelegates JustInTimeLoader PrebuiltLoader Tracing',
        'common': 'Diagnostics MachOAnalyzer MachOFile MachOLoaded MachOLayout DyldSharedCache FileManager '
                  'CachePatching Utils MurmurHash MetadataVisitor PerfectHash',
        'lsl': 'Allocator PVLEInt64'
    }.items():
        sources_to_build.extend(dyld / part / (name + '.cpp') for name in units.split())

    def compile_object(path):
        obj = work / (path.stem + '.o')
        extra = ['-include', 'vector'] if path.stem == 'PerfectHash' else []
        proc = sp.run([*flags, *extra, '-c', path, '-o', obj], cwd=dyld, capture_output=True, text=True)
        if proc.returncode:
            raise ValueError(proc.stderr)
        return obj

    with ThreadPoolExecutor(max_workers=5) as pool:
        objects = list(pool.map(compile_object, sources_to_build))
    deps = {Path(key).name for key, _ in catalog} | {'libc++.1.dylib', 'libSystem.B.dylib'}
    binary = work / 'AppleResolve'
    sp.run(['xcrun', 'ld', '-arch', 'arm64', '-platform_version', 'ios', '18.0', '18.0',
            '-dead_strip', '-sectcreate', '__DATA_CONST', '__sdkfixture', reference,
            '-sectalign', '__DATA_CONST', '__sdkfixture', '4000', '-o', binary, *objects,
            *[old / (lib + '.tbd') for lib in sorted(deps)]], check=True)
    sp.run(['codesign', '-fs', '-', binary], check=True)
    sp.run(['codesign', '--verify', '--strict', binary], check=True)
    print(f'Signed {len(catalog)+1}-import test: {sha(binary)}', flush=True)
    result = OUT / binary.name
    binary.replace(result)
    return result


def test_phone(helper, program, shared):
    command = f"""set -eu
echo '{sha(shared)}  /usr/lib/EncoreApps16.dylib' | sha256sum -c -
program=$(mktemp /usr/local/bin/encore-resolve.XXXXXXXX)
trap 'rm -f "$program"' EXIT
cat > "$program"
echo "{sha(program)}  $program" | sha256sum -c -
chmod 755 "$program"
"$program" """
    sp.run([helper, command], input=program.read_bytes(), check=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--download', action='store_true', help='Retrieve missing Apple public source archives')
    parser.add_argument('--library', type=Path, default=ROOT / 'build/mobile/EncoreApps16.dylib')
    parser.add_argument('--sdk', type=Path, default=os.getenv('ENCORE_IOS16_TBDS', '/private/tmp/ios16_tbds'))
    parser.add_argument('--phone', type=Path)
    options = parser.parse_args()
    OUT.mkdir(exist_ok=True, parents=True)
    with tempfile.TemporaryDirectory(dir=OUT) as tmp:
        program = build(Path(tmp), options)
        if options.phone:
            test_phone(options.phone, program, options.library)

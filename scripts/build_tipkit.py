"""Build an isolated iOS 16 TipKit backport and its Swift client."""
import re
import subprocess as sp
import sys
from pathlib import Path

from apple_platform import target_platform
from client_linkage import client_linkage

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'build/tipkit'
sys.path.insert(0, str(ROOT / 'scripts/modern/foundation'))
import build_foundation_seam as seam
import upstream


def predicates():
    # Compile only the expressions used by tip rules, without the variadic
    # Predicate container (its type packs require the newer Swift runtime).
    generated = upstream.generate(seam.fetch_upstream(), OUT / 'upstream')
    support = (seam.SEAM_SOURCES / 'PredicateSupport.swift').read_text()
    counter = support.split('@available(')[0].replace('import Foundation', 'import Darwin')
    (OUT / 'Support.swift').write_text(counter + '\n@frozen public enum PredicateExpressions {}\n')
    sources = [OUT / 'Support.swift']
    for name in ['CodingKeys', 'Predicate_PredicateBindings', 'Predicate_PredicateExpression',
                 'Predicate_KeyPath+Inspection', 'Predicate_Expressions_Comparison',
                 'Predicate_Expressions_Equality']:
        file = generated / ('upstream_' + name + '.swift')
        text = re.sub(r'^@available\(macOS 14[^\n]+\n', '', file.read_text(), flags=re.M)
        if name == 'Predicate_PredicateBindings':
            start = text.index('    public init<each T>')
            end = text.index('    public subscript', start)
            text = text[:start] + '    public init() { storage = [] }\n' + text[end:]
        file.write_text(text.replace('import Foundation', 'import Darwin'))
        sources.append(file)
    return sources


def sdk_client(flags, lib):
    # No search path for our module. Compile this fixture against Apple's
    # declarations, then link it to the backport and the two runtime helpers.
    flags = ['arm64-apple-ios17.0-macabi' if flag == 'arm64-apple-ios16.0-macabi' else flag
             for flag in flags]
    obj, tbd, binary = [OUT / name for name in ('sdk.o', 'Runtime.tbd', 'sdk-client')]
    sp.run(flags + ['-Xfrontend', '-disable-concrete-type-metadata-mangled-name-accessors',
                    '-Xfrontend', '-disable-autolink-framework', '-Xfrontend', 'TipKit',
                    '-c', ROOT / 'tests/tipkit/SDK.swift', '-o', obj], check=True)
    tbd.write_text("""--- !tapi-tbd
tbd-version: 4
targets: [ arm64-maccatalyst ]
install-name: '/usr/lib/EncoreApps16.dylib'
exports:
  - targets: [ arm64-maccatalyst ]
    symbols: [ _swift_getOpaqueTypeConformance2, _swift_getOpaqueTypeMetadata2 ]
...
""")
    sp.run(flags + [obj, lib, tbd, '-o', binary], check=True)
    refs = {name for name in sp.check_output(['nm', '-ju', obj], text=True).split() if 'TipKit' in name}
    linked = {e['name'] for e in client_linkage(binary)['entries']
              if e['libpath'] == '@loader_path/TipKit' and not e['weak']}
    if not refs or refs - linked:
        raise RuntimeError(f'Unbound SDK references: {refs - linked}')
    print(len(refs), 'SDK TipKit bindings verified')
    return binary


def build():
    OUT.mkdir(exist_ok=True, parents=True)
    sdk = Path(sp.check_output(['xcrun', '--show-sdk-path'], text=True).strip())
    flags = seam.swift_flags(sdk)
    flags = flags[:flags.index('-module-name')] + ['-suppress-warnings', '-no-stdlib-rpath']
    sp.run(flags + ['-module-name', 'TipPredicates', '-module-abi-name', 'Foundation',
                    '-emit-module', '-emit-module-path', 'TipPredicates.swiftmodule',
                    '-emit-object', *predicates(), '-o', 'Predicates.o'], cwd=OUT, check=True)

    (OUT / 'Version.s').write_text(seam.VARIANT_OS_FORWARDER)
    sp.run(['clang', '-target', 'arm64-apple-ios16.0-macabi', '-c', 'Version.s', '-o', 'Version.o'],
           cwd=OUT, check=True)
    sp.run(flags + ['-I', OUT, '-module-name', 'TipKit', '-emit-module', '-emit-module-path',
                    'TipKit.swiftmodule', '-emit-library', *sorted((ROOT / 'shims/tipkit').glob('*.swift')),
                    'Predicates.o', 'Version.o', '-Xlinker', '-headerpad_max_install_names',
                    '-Xlinker', '-install_name', '-Xlinker', '@loader_path/TipKit',
                    '-o', 'TipKit'], cwd=OUT, check=True)

    lib = OUT / 'TipKit'
    client = OUT / 'tip-client'
    required = set((ROOT / 'tests/tipkit/required.txt').read_text().split())
    symbols = set(sp.check_output(['nm', '-gjU', lib], text=True).split())
    if not required or required - symbols:
        raise RuntimeError(f'Missing TipKit symbols: {required - symbols}')
    print(len(required), 'TipKit exports verified')
    sp.run(flags + ['-I', OUT, '-Xfrontend', '-disable-concrete-type-metadata-mangled-name-accessors',
                    ROOT / 'tests/tipkit/Client.swift', lib, '-o', client], cwd=OUT, check=True)
    sdk_test = sdk_client(flags, lib)
    sp.run(['install_name_tool', '-id', '/System/Library/Frameworks/TipKit.framework/TipKit', lib], check=True)
    for binary in (lib, client, sdk_test):
        target_platform(binary, device=True, preserve_minimum=True)
        sp.run(['codesign', '-fs', '-', binary], check=True)
        sp.run(['codesign', '--verify', '--strict', binary], check=True)


if __name__ == '__main__':
    build()

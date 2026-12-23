#!/usr/bin/env python3
"""Build a provider-specific Swift backport list from SDK interfaces and shared exports.

The inputs contain no app names or app import lists. The client and the
developer loader both consult the same table. Missing implementations
stay missing, even if a similarly named implementation exists elsewhere.
"""
import argparse
from collections import Counter, defaultdict
from pathlib import Path
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]
DEFAULT = ROOT / 'build/sdk'
SWIFT = '/usr/lib/swift/'
FRAMEWORKS = '/System/Library/Frameworks/'
MODULES = ('SwiftUI', 'UIKit', 'AppIntents', 'WidgetKit', 'Foundation',
           'CoreGraphics', 'Network', 'PhotosUI', 'HealthKit', 'Accessibility',
           'DeveloperToolsSupport', 'libswiftCore', 'libswift_Concurrency', 'libswiftDispatch')
OVERLAYS = ('UIKit', 'CoreGraphics', 'Network', 'PhotosUI', 'HealthKit')
RUNTIME = frozenset(('_swift_getTypeByMangledNameInContext2', '_swift_getOpaqueTypeConformance2',
                     '_swift_getOpaqueTypeMetadata2', '_swift_getTypeByMangledNameInContextInMetadataState2',
                     '_swift_getExtendedFunctionTypeMetadata', '_swift_conformsToProtocol2'))
API = re.compile(r'(?<![A-Za-z0-9_.$])_(?:\$s[a-zA-Z0-9_$]+|swift_[A-Za-z0-9_]+)(?![A-Za-z0-9_.$])')


def path_for(module):
    if module.startswith('libswift'):
        return SWIFT + module + '.dylib'
    return f'{FRAMEWORKS}{module}.framework/{module}'


def names(path):
    if not path.is_file():
        return set()
    # Only names exported from the declarations are relevant. Some framework
    # declarations include nested re-exported documents.
    return set(API.findall(path.read_text()))


def public_api(sdk, module):
    if module.startswith('libswift'):
        return names(sdk / 'usr/lib/swift' / (module + '.tbd'))
    result = set()
    suffix = f'System/Library/Frameworks/{module}.framework/{module}.tbd'
    for root in (sdk, sdk / 'System/iOSSupport'):
        result |= names(root / suffix)
    return result


SHARED = '/usr/lib/EncoreApps16.dylib'


def provider_map(sdk, old, library):
    subprocess.run(['codesign', '--verify', '--strict', library], check=True)
    exports = set(subprocess.check_output(['nm', '-gjU', library], text=True).splitlines())
    exports = {s for s in exports if s.startswith('_$s') or s in RUNTIME}
    result = {}
    for module in MODULES:
        declaration = old / (Path(path_for(module)).name + '.tbd')
        if not declaration.is_file():
            raise ValueError(f'Missing declaration {declaration}')
        system = names(declaration)
        available = public_api(sdk, module)
        if module == 'SwiftUI':
            available |= public_api(sdk, 'SwiftUICore')
        selected = dict.fromkeys(available & exports, SHARED)
        if module in OVERLAYS:
            # The new SDK may expose a Swift overlay in its parent framework.
            # Request the existing Swift implementation, never a duplicate.
            overlay = 'libswift' + module
            local = old / (overlay + '.dylib.tbd')
            if local.is_file():
                symbols = names(local) & (available | public_api(sdk, overlay))
                selected.update(dict.fromkeys(symbols, path_for(overlay)))
        for symbol in selected.keys() - system:
            if symbol.startswith('_$s') or symbol in RUNTIME:
                result[path_for(module), symbol] = selected[symbol]
    return result


def collect(sdk, old, library):
    return sorted(provider_map(sdk, old, library))


def link_inputs(providers, requests, out):
    """Build supplemental link inputs for exact missing pairs in a new client."""
    grouped = defaultdict(list)
    seen = set()
    for pair in sorted(set(requests)):
        source = providers.get(pair)
        if not source:
            raise ValueError(f'No fallback for {pair}')
        symbol = pair[1]
        if symbol in seen:
            raise ValueError(f'Ambiguous import {symbol}')
        seen.add(symbol)
        grouped[source].append(symbol)
    out.mkdir(parents=True, exist_ok=True)
    files = []
    for source, symbols in sorted(grouped.items()):
        path = out / (Path(source).name + '.tbd')
        entries = ',\n      '.join(repr(s) for s in symbols)
        path.write_text(f"""--- !tapi-tbd
tbd-version: 4
targets: [ arm64-ios ]
install-name: '{source}'
exports:
  - targets: [ arm64-ios ]
    symbols: [ {entries} ]
...
""")
        files.append(path)
    return files


def generate(providers, out):
    catalog = sorted(providers)
    out.mkdir(parents=True, exist_ok=True)
    (out / 'SDK16Routes.inc').write_text(''.join(
        f'{{"{path}", "{sym}", "{providers[path, sym]}"}},\n' for path, sym in catalog))
    table = ''.join(f'{path}\t{name}\n' for path, name in catalog)
    (out / 'SDK16.tsv').write_text(table)
    (out / 'SDK16.inc').write_text(''.join(f'{{"{path}", "{sym}"}},\n' for path, sym in catalog))
    for name, count in sorted(Counter(Path(path).name for path, _ in catalog).items()):
        print(f'{name}  {count}')
    print(f'{len(catalog)} provider and symbol pairs')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--old', type=Path, default=Path(str(Path(__file__).resolve().parent.parent / 'build/sdk131/ios16_tbds')))
    parser.add_argument('--library', type=Path, default=ROOT / 'build/mobile/EncoreApps16.dylib')
    parser.add_argument('--out', type=Path, default=DEFAULT)
    parser.add_argument('--requests', type=Path, help='TSV of missing provider/symbol pairs for a new link')
    args = parser.parse_args()
    root = Path(subprocess.check_output(['xcrun', '--show-sdk-path'], text=True).strip())
    providers = provider_map(root, args.old, args.library)
    generate(providers, args.out)
    (args.out / 'SDK16-providers.tsv').write_text(''.join(
        f'{path}\t{name}\t{source}\n' for (path, name), source in sorted(providers.items())))
    if args.requests:
        pairs = [tuple(line.split('\t')) for line in args.requests.read_text().splitlines()]
        for path in link_inputs(providers, pairs, args.out / 'link'):
            print(path)

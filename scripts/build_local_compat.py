#!/usr/bin/env python3
"""Build the local, non-tracing iOS 16 UI compatibility library on macOS."""
from hashlib import sha256
from pathlib import Path
import os
import re
import subprocess
import sys
import tempfile

import compat_symbols
from apple_platform import target_platform
from pack_symbols import package

ROOT = Path(__file__).resolve().parents[1]
SHIMS = ROOT / 'shims'
LOCAL = ROOT / 'local/takeover'
BASE = LOCAL / 'base'
BUNDLE = LOCAL / 'assets-local/Assets_Assets.bundle'
OPUS = Path(os.environ.get('ENCORE_OPUS_PREFIX', '/opt/homebrew/opt/opus')).resolve()
AUDIO_LINK = ['-Wl,-load_hidden,' + str(OPUS / 'lib/libopus.a'), '-framework', 'CoreMedia']
OUTPUT = ROOT / 'build/encorecompat.dylib'

# The local baseline supplies compatibility modules that have no source
# checkout here. New modules are built from shims/ in a fresh work directory.
OBJECTS = """
views.o aliases.o base/dts/dts.o base/dshim/attrs.o base/edinit/initwrapper.o
base/streamcompat/stream.o base/swiftui_shim/support/support.o base/swiftui_shim/swiftui.o
base/swiftui_shim/impl/bridge.o ext.o base/swiftui_ext/alias.o
base/lazystate/ls.o base/lazystate/alias.o resources.o glyphs.o
base/uishim/uikit_shim.o base/array_fix/array_fix.o base/array_fix/trampolines.o observation.o
base/synchronization/sync.o base/financekit/financekit.o base/foundation_shim/fs.o
base/conc/ai_next_thunk.o base/override/override.o base/marketplace/marketplace.o
base/dispatchshim/ds.o base/unitcurve/uc.o base/unitcurve/alias.o
base/staticarray/staticarray.o base/staticarray/helper.o base/arraybridge/bridge.o
base/arraybridge/helper.o coord.o base/coord/alias.o base/photosui/photosui.o
base/photosui/alias.o base/traitbridge/tb.o base/traitbridge/alias.o
base/envtrait/envtrait.o base/envtrait/tramp.o base/sui27/sui27.o base/sui27/alias2.o
base/transitions/tr.o base/transitions/alias.o base/placeholder/ph.o base/placeholder/alias.o
""".split()


def compile_all(work, *, mobile=False, diagnostics=()):
    sdk = Path(subprocess.check_output(['xcrun', '--show-sdk-path'], text=True).strip())
    ios = sdk / 'System/iOSSupport'
    frameworks = ios / 'System/Library/Frameworks'
    common = ['swiftc', '-sdk', sdk, '-O', '-whole-module-optimization', '-enable-library-evolution', '-parse-as-library']
    if mobile:
        common += ['-D', 'ENCORE_MOBILE', '-target-cpu', 'apple-a11']
    catalyst = ['-target', 'arm64-apple-ios16.0-macabi', '-F', frameworks, '-I', ios / 'usr/include']
    desktop = ['-target', 'arm64-apple-macosx13.0']

    def run(args):
        subprocess.run(args, cwd=work, check=True)

    resources = SHIMS / 'resources'
    run(common + catalyst + ['-module-name', 'DeveloperToolsSupport', '-emit-module',
                             '-emit-module-path', 'DeveloperToolsSupport.swiftmodule', resources / 'dts.swift'])
    for module, files, obj in [
        ('Observation', (SHIMS / 'observation').glob('*.swift'), 'observation.o'),
        ('EncoreSwiftUIExt', [SHIMS / 'extensions/ext.swift'], 'ext.o'),
        ('EncoreCoord', [SHIMS / 'coordinate/coord.swift'], 'coord.o'),
        ('EncoreResources', resources.glob('*wrappers.swift'), 'resources.o'),
        ('EncoreViews', (SHIMS / 'subviews').glob('*.swift'), 'views.o')
    ]:
        flags = desktop if module == 'Observation' else catalyst
        run(common + flags + ['-I', work, '-module-name', module, '-emit-object', *sorted(files), '-o', obj])
        if module != 'Observation':
            target_platform(work / obj)

    if mobile:
        # Use each app's own asset catalog. No ChatGPT resources in this build.
        (work / 'glyphs.c').write_text('const void *encore_symbol(const char *s, long *len) { *len=0; return 0; }\n')
        run(common + catalyst + ['-module-name', 'EncoreIntents', '-emit-object',
                                 *sorted((SHIMS / 'intents').glob('*.swift')), *sorted((SHIMS / 'mobile').glob('*.swift')),
                                 SHIMS / 'widgets/IntentConfiguration.swift', '-o', 'intents.o'])
        target_platform(work / 'intents.o')
    else:
        package(BUNDLE, work / 'glyphs.c')
    run(['clang', *desktop, '-O2', '-c', 'glyphs.c', '-o', 'glyphs.o'])
    compat_symbols.resolve(SHIMS, BASE, work, mobile=mobile)
    if mobile:
        with (work / 'aliases.s').open('a') as aliases:
            for folder in ('intents', 'mobile', 'widgets'):
                for pair in (SHIMS / folder / 'aliases.txt').read_text().splitlines():
                    if not pair.strip():
                        continue
                    target, source = pair.split()
                    aliases.write(f'\n.globl {target}\n.set {target}, {source}\n')
        # Use the same names for the exported aliases and extension-only weak bindings.
        widget_names = (SHIMS / 'widgets/aliases.txt').read_text().splitlines()
        widget_names.extend((SHIMS / 'widgets/weak.txt').read_text().splitlines())
        (work / 'WidgetBindings.inc').write_text(''.join(
            f'WIDGET_BINDING(widgetRef{i}, "{pair.split()[0]}")\n'
            for i, pair in enumerate(widget_names) if pair.strip()))
    run(['clang', *desktop, '-c', 'aliases.s', '-o', 'aliases.o'])
    objects = [LOCAL / f if f.startswith('base/') else work / f for f in OBJECTS]
    reexports = [f'-Wl,-reexport_library,{BASE}/rx/libswift{lib}.tbd' for lib in ['Network', 'UIKit', 'CoreGraphics']]
    install_name = '/usr/lib/encorecompat.dylib'
    if mobile:
        # Avoid the other app's placeholder exports and application-specific overrides.
        objects = [o for o in objects if o.name not in ('override.o', 'sync.o', 'financekit.o', 'marketplace.o',
                                                          'ai_next_thunk.o')]  # replaced by shims/mobile/AsyncIterator*
        objects.append(work / 'intents.o')
        traits = SHIMS / 'trait-storage'
        run(common + desktop + ['-module-name', 'UIKit', '-import-objc-header', traits / 'Traits.h',
                                '-emit-object', traits / 'Traits.swift', '-o', 'traits.o'])
        objects = [work / 'traits.o' if obj == BASE / 'uishim/uikit_shim.o' else obj for obj in objects]
        run(common + catalyst + ['-module-name', 'EncoreLazyState', '-emit-object',
                                 SHIMS / 'lazystate/LazyState.swift', '-o', 'ls.o'])
        target_platform(work / 'ls.o')
        objects = [work / 'ls.o' if obj == BASE / 'lazystate/ls.o' else obj for obj in objects]
        run(common + desktop + ['-module-name', 'EncoreWidgets', '-emit-object',
                                SHIMS / 'widgets/Widgets.swift', '-o', 'widgets.o'])
        objects.append(work / 'widgets.o')
        run(common + desktop + ['-module-name', 'WidgetKit', '-emit-object',
                                SHIMS / 'controls/ControlCenter.swift', '-o', 'controls.o'])
        run(common + desktop + ['-module-name', 'EncorePlacement', '-Xfrontend', '-module-abi-name',
                                '-Xfrontend', 'WidgetKit', '-emit-object', SHIMS / 'widgets/Configuration.swift',
                                SHIMS / 'widgets/Placement.swift', '-o', 'placement.o'])
        objects.append(work / 'placement.o')
        run(common + desktop + ['-module-name', 'EncoreWidgetControls', '-Xfrontend', '-module-abi-name',
                                '-Xfrontend', 'SwiftUI', '-emit-object', SHIMS / 'widgets/ControlWidget.swift',
                                '-o', 'widget-controls.o'])
        objects.append(work / 'widget-controls.o')
        run(common + desktop + ['-module-name', 'EncoreIntentButton', '-Xfrontend', '-module-abi-name',
                                '-Xfrontend', '_AppIntents_SwiftUI', '-emit-object', SHIMS / 'widgets/IntentButton.swift',
                                '-o', 'intent-button.o'])
        objects.append(work / 'intent-button.o')
        objects.append(work / 'controls.o')
        run(common + catalyst + ['-Xfrontend', '-disable-autolink-frameworks', '-module-name', 'CoreLocationSeam',
                                 '-module-abi-name', 'CoreLocation', '-emit-object',
                                 '-import-objc-header', ROOT / 'shims/location/LocationSessions.h', ROOT / 'shims/location/LocationSessions.swift', '-o', 'location.o'])
        target_platform(work / 'location.o')
        objects.append(work / 'location.o')
        run(common + desktop + ['-module-name', 'FinanceKit', '-emit-object',
                                SHIMS / 'finance/FinanceStore.swift', '-o', 'finance.o'])
        objects.append(work / 'finance.o')
        run(common + desktop + ['-module-name', 'MarketplaceKit', '-emit-object',
                                SHIMS / 'marketplace/AppDistributor.swift', '-o', 'marketplace.o'])
        objects.append(work / 'marketplace.o')
        # Date and Duration format styles added after iOS 16 (AnchoredRelativeFormatStyle, DiscreteFormatStyle),
        # from the Foundation port EncoreModern16 uses, under Apple's mangled names (mobile/foundation-dates.txt).
        sys.path.insert(0, str(Path(__file__).resolve().parent / 'modern/foundation'))
        import build_foundation_seam as seam
        dates = work / 'foundation-dates.o'
        run(seam.swift_flags(Path(sdk)) + ['-emit-object', *[seam.SEAM_SOURCES / (name + '.swift') for name in
            ('DiscreteFormatStyle', 'DateStyles', 'DateRelativeStyles', 'DurationStyles')], '-o', dates])
        target_platform(dates)
        wanted = (SHIMS / 'mobile/foundation-dates.txt').read_text().split()
        text, aliased, _ = seam.make_aliases(dates, wanted)
        (work / 'foundation-dates.s').write_text(text)
        run(['clang', *desktop, '-c', 'foundation-dates.s', '-o', 'foundation-dates-aliases.o'])
        objects.extend([dates, work / 'foundation-dates-aliases.o'])
        (work / 'foundation-dates.unexport').write_text(
            '\n'.join(sorted(set(seam.nm_defined(dates)) - set(wanted))) + '\n')
        objects.extend(sorted((SHIMS / 'mobile').glob('*.c')))
        objects.append(SHIMS / 'modern/runtime/Availability.c')   # `#available` for widget extensions (rewrite_app.py)
        for source in sorted((SHIMS / 'mobile').glob('*.m')):
            obj = work / (source.stem + '.o')
            run(['clang', *catalyst, '-isysroot', sdk, '-mcpu=apple-a11', '-fobjc-arc', '-fblocks',
                 '-I', OPUS / 'include', '-O2', '-Wno-deprecated-declarations', '-c', source, '-o', obj])
            target_platform(obj)
            objects.append(obj)
        for source in sorted((SHIMS / 'mobile').glob('*.s')):
            obj = work / (source.stem + '.o')
            run(['clang', *desktop, '-c', source, '-o', obj])
            objects.append(obj)
        objects.extend(diagnostics)
        if mobile:
            import build_missing
            taken = set().union(*(build_missing.defined(o) for o in objects if str(o).endswith('.o')))
            objects.extend(build_missing.without_duplicates(build_missing.compile_objects(work), taken, work))
        (work / 'stubs.s').write_text('.text\n')
        install_name = '/usr/lib/EncoreApps16.dylib'
        # The host SDK cannot resolve the device-only framework symbols in
        # these objects. Bind against the actual iOS 16 declarations so this
        # library also loads for a client that hasn't imported SwiftUI yet.
        declarations = Path(os.environ.get('ENCORE_IOS16_TBDS', str(Path(__file__).resolve().parent.parent / 'build/sdk131/ios16_tbds'))).resolve()
        for framework in ('SwiftUI', 'UIKit', 'WidgetKit', 'StoreKit', 'libswiftUIKit.dylib', 'libswiftNetwork.dylib'):
            name = framework + '.tbd'
            source = (declarations / name).read_text()
            swift = framework.endswith('.dylib')
            path = ('/usr/lib/swift/' + framework if swift else
                    f'/System/Library/Frameworks/{framework}.framework/{framework}')
            if f"'{path}'" not in source or 'arm64-ios' not in source:
                raise ValueError(f'Expected an iOS 16 declaration for {framework}')
            declaration = work / name
            declaration.write_text(source.replace('arm64-ios', 'arm64-macos'))
            if swift:
                reexports = [flag for flag in reexports if not flag.endswith('/' + name)]
                reexports.append(f'-Wl,-reexport_library,{declaration}')
            else:
                objects.append(declaration)
        for overlay in ('HealthKit', 'PhotosUI'):
            decl = work / f'libswift{overlay}.tbd'
            decl.write_text((BASE / 'rx/libswiftUIKit.tbd').read_text().replace('libswiftUIKit', 'libswift' + overlay))
            reexports.append(f'-Wl,-reexport_library,{decl}')
    run(['clang', '-target', 'arm64-apple-macosx14.0', '-isysroot', sdk, '-F', frameworks,
         '-dynamiclib', '-install_name', install_name,
         '-Wl,-undefined,dynamic_lookup', '-Wl,-not_for_dyld_shared_cache', *reexports,
         *(['-Wl,-unexported_symbols_list,foundation-dates.unexport'] if mobile else []),
         '-o', 'compat.dylib', SHIMS / 'runtime/compat.c', SHIMS / 'subviews/Traits.c', 'stubs.s',
         *objects, *([*AUDIO_LINK, '-lc++', '-I', work, '-DENCORE_WIDGET_BINDINGS'] if mobile else []), '-L' + str(sdk / 'usr/lib/swift'), '-lswiftCore', '-lswiftDispatch', '-lswift_Concurrency'])
    result = work / 'compat.dylib'
    target_platform(result, device=True)
    if mobile:
        # Non-lazy weakening cannot fix lazy calls under RTLD_NOW. Require
        # named providers for every mandatory reference in the mobile build.
        imports = subprocess.check_output(['nm', '-m', result], text=True)
        flat = [line.strip() for line in imports.splitlines()
                if '(undefined)' in line and '(dynamically looked up)' in line
                and 'weak external' not in line]
        if flat:
            raise ValueError('Unbound mandatory mobile imports: ' + repr(flat))
    weaken_flat_imports(result)
    run(['codesign', '-f', '-s', '-', result])
    run(['codesign', '-v', result])
    return result


def weaken_flat_imports(path):
    """Mark every flat-namespace (dynamic_lookup) non-lazy bind weak.

    The compat library references some optional framework symbols through
    -undefined dynamic_lookup. A process that never loads that framework must still be able
    to load the library; only code paths of apps that use the framework touch those slots."""
    import struct
    data = bytearray(Path(path).read_bytes())
    ncmds = struct.unpack_from('<I', data, 16)[0]
    off, info = 32, None
    for _ in range(ncmds):
        cmd, size = struct.unpack_from('<II', data, off)
        if cmd in (0x22, 0x80000022):
            info = struct.unpack_from('<10I', data, off + 8)
        off += size
    if not info:
        return 0
    bind_off, bind_size = info[2], info[3]
    p, end, flat, changed = bind_off, bind_off + bind_size, False, 0

    def uleb(q):
        while data[q] & 0x80:
            q += 1
        return q + 1
    while p < end:
        b = data[p]
        op, imm = b & 0xF0, b & 0x0F
        p += 1
        if op == 0x10:
            flat = False
        elif op == 0x20:
            flat = False
            p = uleb(p)
        elif op == 0x30:
            flat = imm == 0x0E
        elif op == 0x40:
            if flat and not imm & 1:
                data[p - 1] = b | 1
                changed += 1
            while data[p]:
                p += 1
            p += 1
        elif op in (0x60, 0x70, 0x80, 0xA0):
            p = uleb(p)
        elif op == 0xC0:
            p = uleb(uleb(p))
    Path(path).write_bytes(bytes(data))
    return changed


def validate(result):
    required = {
        '_$s7SwiftUI18SubviewsCollectionVAA4ViewAAMc',
        '_$s7EncoreX7SectionVMa',
        '_$s7SwiftUI24ZoomNavigationTransitionVMa',
        '_$s7SwiftUI14ScrollGeometryVMa',
        '_$s7SwiftUI4ViewPAAE16onGeometryChange3for2of6actionQrqd__m_qd__AA0E5ProxyVcyqd___qd__tctSQRd__lFQOMQ',
        '_$s7SwiftUI4ViewPAAE22onScrollGeometryChange3for2of6actionQrqd__m_qd__AA0eF0Vcyqd___qd__tctSQRd__lFQOMQ',
        '_$s7SwiftUI17_ShapeSubtractionVMn',
        '_$s7Symbols19SymbolEffectOptionsVMa',
        '_$s7SwiftUI4ViewPAAE10searchable4text11isPresented9placement6promptQrAA7BindingVySSG_AJySbGAA20SearchFieldPlacementVAA4TextVSgtFQOMQ',
        '_$s7SwiftUI4ViewPAAE14scrollPosition2id6anchorQrAA7BindingVyqd__SgG_AA9UnitPointVSgtSHRd__lFQOMQ',
        '_$s7SwiftUI24SearchUnavailableContentV5LabelVMn',
        '_encore_quote_changed', '_encore_symbol', '_encore_observation_changed', '_encore_row_actions_changed',
    }
    stubs = set(re.findall(r'^\.globl (.+)$', (result.parent / 'stubs.s').read_text(), re.MULTILINE))
    exports = set(subprocess.check_output(['nm', '-gjU', result], text=True).splitlines())
    missing = required - (exports - stubs)
    if missing:
        raise ValueError(f'Unresolved compatibility functions: {sorted(missing)}')
    data = result.read_bytes()
    for token in (b'/private/var/tmp/', b'/tmp/encorecompat', b'RESTORE CHECK', b'OPENED ROW', b'MUT ', b'ROW flags ', b'RECONFIG ', b'REFIT ', b'GALLERY ', b'ACTION MODEL ', b'FOOT SwiftUI', b'HOST true'):
        if token in data:
            raise ValueError(f'Unexpected tracing code: {token!r}')


if __name__ == '__main__':
    if not (BASE / 'encorecompat/stubs.s').is_file() or not (BUNDLE / 'Assets.car').is_file():
        raise SystemExit(f'Missing local baseline or symbol bundle under {LOCAL}')
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=OUTPUT.parent) as folder:
        result = compile_all(Path(folder))
        validate(result)
        result.replace(OUTPUT)
    print(sha256(OUTPUT.read_bytes()).hexdigest(), OUTPUT)

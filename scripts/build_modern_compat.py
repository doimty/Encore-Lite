#!/usr/bin/env python3
"""Build /usr/lib/EncoreModern16.dylib: the compat library for apps that run iOS 27 SwiftUI
(EncoreModern, scripts/modern/build_modern.py).

It is the mobile compat library (build_local_compat.compile_all) minus everything that extends or
links iOS 16 SwiftUI/WidgetKit (an app must never load iOS 16 SwiftUI next to SwiftUI 27), plus:
  * shims/modern/      the seam iOS 27 frameworks need from iOS 16 (C/ObjC; Swift per module dir)
  * the Swift runtime back-deployment objects (scripts/modern/swiftrt/proto), including Apple's own
    Observation module in place of shims/observation (which drives iOS 16 SwiftUI's graph).
"""
import json
import os
import struct
import re
import subprocess
import sys
import tempfile
from hashlib import sha256
from pathlib import Path

import build_local_compat as base
from apple_platform import target_platform

ROOT = base.ROOT
SHIMS = base.SHIMS
OUT = ROOT / 'build/modern/compat'
SWIFTRT = ROOT / 'build/modern/swiftrt/proto'
INSTALL = '/usr/lib/EncoreModern16.dylib'
OLD_UI = re.compile(r'(7SwiftUI|11SwiftUICore|14AttributeGraph)')       # may be neither defined nor referenced
OLD_UI_REF = re.compile(r'(7SwiftUI|11SwiftUICore|14AttributeGraph|9WidgetKit)')  # may not be referenced
# SwiftUI-16-specific mobile sources (graph refresh, hosting nudges, view tracing).
# Seam parts that are ready to ship (agents work in other shims/modern subdirectories until they are
# reviewed and listed here). C/ObjC: subdirectories of shims/modern; Swift: module names under shims/modern/swift.
READY_C = {'runtime', 'uikit', 'graphics'}
READY_SWIFT = {'UIKit', 'CoreText', 'CoreGraphics', 'DataDetection', 'SFSymbols', 'Accessibility',
               'CommunicationsUI', 'MusicKit', 'PhotosIntelligence', 'IntelligenceFlowProto', 'IntelligenceFlow',
               'GeoServices', 'IntelligencePlatform', 'FoundationModels', 'GenerativeModels', 'JetEngine',
               'AppIntents_UIKit', 'AVFoundation', 'Metal', 'WidgetKit', 'XPC', 'os', 'Network', 'PhotosUI'}
# Seams for frameworks whose real iOS 16 module (or its SDK declarations) must stay importable: compiled as module
# Encore<Dir>Seam with -module-abi-name <ABI name>, so top-level types mangle like Apple's and members of extensions carry
# `(extension in <ABI name>)`; the names the compiler cannot produce are forced with @_silgen_name. Only the new API is
# defined (see docs/modern/overlay-gaps.md); nothing here may redefine an export of the iOS 16 framework.
ABI_SEAMS = {'AppIntents_UIKit': '_AppIntents_UIKit', 'AVFoundation': 'AVFoundation', 'Metal': 'Metal',
             'WidgetKit': 'WidgetKit', 'XPC': 'XPC', 'os': 'os', 'Network': 'Network', 'PhotosUI': 'PhotosUI'}
READY_PARTS = {'Foundation'}   # seams with their own build step
SKIP_MOBILE = {'Graph.c', 'HostingNudge.m', 'Accessibility.swift', 'Controls_AdaptiveGlyph.m'}


def nm(path, flags):
    return subprocess.check_output(['nm', flags, str(path)], text=True).split()


def ui_bound(obj, provided=frozenset()):
    """Does an object define, or reference (beyond what this library provides), iOS 16 SwiftUI-family symbols?"""
    defined = set(nm(obj, '-gjU'))
    undefined = set(nm(obj, '-ju')) - set(provided)
    return any(OLD_UI.search(s) for s in defined) or any(OLD_UI_REF.search(s) for s in undefined)


def main():
    sdk = Path(subprocess.check_output(['xcrun', '--show-sdk-path'], text=True).strip())
    ios = sdk / 'System/iOSSupport'
    frameworks = ios / 'System/Library/Frameworks'
    common = ['swiftc', '-sdk', sdk, '-O', '-whole-module-optimization', '-enable-library-evolution',
              '-parse-as-library', '-D', 'ENCORE_MOBILE', '-D', 'ENCORE_MODERN', '-target-cpu', 'apple-a11']
    catalyst = ['-target', 'arm64-apple-ios16.0-macabi', '-F', frameworks, '-I', ios / 'usr/include']
    # Seam Swift units must not auto-link desktop frameworks (AppKit via the Catalyst SDK); everything is bound
    # through explicit iOS 16 declarations or looked up at load time.
    noauto = ['-Xfrontend', '-disable-autolink-frameworks']
    desktop = ['-target', 'arm64-apple-macosx13.0']
    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=OUT) as tmp:
        work = Path(tmp)

        def run(args):
            subprocess.run([str(a) for a in args], cwd=work, check=True)

        objects = []
        # Swift sources of shims/mobile and shims/intents that do not use iOS 16 SwiftUI.
        swift = [p for p in sorted((SHIMS / 'intents').glob('*.swift')) + sorted((SHIMS / 'mobile').glob('*.swift'))
                 if p.name not in SKIP_MOBILE and not re.search(r'^\s*import\s+(SwiftUI|WidgetKit)\b', p.read_text(), re.M)]
        run(common + catalyst + ['-module-name', 'DeveloperToolsSupport', '-emit-module',
                                 '-emit-module-path', 'DeveloperToolsSupport.swiftmodule', SHIMS / 'resources/dts.swift'])
        run(common + catalyst + ['-I', work, '-module-name', 'EncoreIntents', '-emit-object', *swift, '-o', 'intents.o'])
        target_platform(work / 'intents.o')
        objects.append(work / 'intents.o')
        # SwiftUI-free backports of shims/subviews (Swift 6 concurrency isolation overloads, stdlib
        # pre-specializations, UIUpdateLink, UIKit 17+ helpers).
        views = [p for p in sorted((SHIMS / 'subviews').glob('*.swift'))
                 if not re.search(r'^\s*import\s+(SwiftUI|WidgetKit)\b', p.read_text(), re.M)]
        run(common + catalyst + noauto + ['-module-name', 'EncoreViews', '-emit-object', *views, '-o', 'views.o'])
        target_platform(work / 'views.o')
        objects.append(work / 'views.o')
        # Stand-in for iOS 16 Network declarations used by shims/modern/swift/Network (not linked).
        run(common + catalyst + noauto + ['-module-name', 'NetworkStub', '-module-abi-name', 'Network', '-emit-module',
                                 '-emit-module-path', work / 'NetworkStub.swiftmodule', '-emit-object',
                                 SHIMS / 'modern/stubs/Network/Stub.swift', '-o', work / 'network-stub.o'])
        traits = SHIMS / 'trait-storage'
        uikit_seam = 'uikit' in READY_C
        if uikit_seam:
            # Stand-ins for SwiftUI types in UIKit 27 signatures: a module named SwiftUICore with SwiftUI's ABI
            # name, used only for type-checking the UIKit seam (stub.o is never linked).
            run(common + catalyst + noauto + ['-module-name', 'SwiftUICore', '-module-abi-name', 'SwiftUI', '-emit-module',
                                     '-emit-module-path', work / 'SwiftUICore.swiftmodule', '-emit-object',
                                     *sorted((SHIMS / 'modern/uikit/stub').glob('*.swift')), '-o', work / 'stub.o'])
            # Trait storage + the iOS 17-27 trait API, one UIKit unit.
            run(common + catalyst + noauto + ['-I', work, '-module-name', 'UIKit', '-import-objc-header',
                                     SHIMS / 'modern/uikit/TraitsPlus.h', '-emit-object', traits / 'Traits.swift',
                                     SHIMS / 'modern/uikit/TraitsPlus.swift', '-o', 'traits.o'])
            target_platform(work / 'traits.o')
        else:
            run(common + desktop + ['-module-name', 'UIKit', '-import-objc-header', traits / 'Traits.h',
                                    '-emit-object', traits / 'Traits.swift', '-o', 'traits.o'])
        objects.append(work / 'traits.o')
        run(common + catalyst + noauto + ['-module-name', 'CoreLocationSeam', '-module-abi-name', 'CoreLocation',
                                          '-emit-object', '-import-objc-header', SHIMS / 'location/LocationSessions.h', SHIMS / 'location/LocationSessions.swift', '-o', 'location.o'])
        target_platform(work / 'location.o')
        objects.append(work / 'location.o')
        for module, src in (('WidgetKit', SHIMS / 'controls/ControlCenter.swift'),
                            ('FinanceKit', SHIMS / 'finance/FinanceStore.swift'),
                            ('MarketplaceKit', SHIMS / 'marketplace/AppDistributor.swift')):
            obj = work / (module + '.o')
            run(common + desktop + ['-module-name', module, '-emit-object', src, '-o', obj])
            objects.append(obj)
        for source in sorted((SHIMS / 'mobile').glob('*.c')):
            if source.name not in SKIP_MOBILE:
                obj = work / ('mobile_' + source.stem + '.o')
                run(['clang', '-target', 'arm64-apple-macosx14.0', '-isysroot', sdk, '-mcpu=apple-a11', '-O2', '-DENCORE_MODERN',
                     '-c', source, '-o', obj])
                objects.append(obj)
        ready = [SHIMS / 'modern' / d for d in sorted(READY_C)]
        for folder in [SHIMS / 'mobile'] + ready:
            for source in sorted(folder.rglob('*.m')) + (sorted(folder.rglob('*.c')) if folder.parent.name == 'modern' else []):
                if source.name in SKIP_MOBILE:
                    continue
                obj = work / (source.parent.name + '_' + source.stem + '.o')
                lang = ['-fobjc-arc', '-fblocks'] if source.suffix == '.m' else []
                run(['clang', *catalyst, '-isysroot', sdk, '-mcpu=apple-a11', *lang, '-I', base.OPUS / 'include', '-O2', '-DENCORE_MODERN',
                     '-Wno-deprecated-declarations', '-c', source, '-o', obj])
                target_platform(obj)
                objects.append(obj)
            for source in sorted(folder.rglob('*.s')):
                obj = work / (source.parent.name + '_' + source.stem + '.o')
                run(['clang', *desktop, '-c', source, '-o', obj])
                objects.append(obj)
        # Swift seam modules: shims/modern/swift/<Module>/*.swift compiled as module <Module>.
        for mod in sorted(p for p in (SHIMS / 'modern' / 'swift').glob('*') if p.is_dir() and p.name in READY_SWIFT):
            files = sorted(mod.glob('*.swift'))
            if files:
                obj = work / ('modern_' + mod.name + '.o')
                extra = []
                if mod.name == 'UIKit':
                    # The SHADOW define adds UIKitAttributes.adaptiveImageGlyph (SwiftUI builds a key path to it);
                    # its duplicate of the overlay's scope type stays unexported (see the link's unexport list).
                    extra = ['-Xfrontend', '-import-underlying-module', '-import-objc-header',
                             SHIMS / 'modern/uikit/UIKitSeam.h', '-D', 'ENCORE_CONTROLS_UIKITATTRIBUTES_SHADOW']
                elif mod.name == 'CoreGraphics':
                    extra = ['-Xfrontend', '-import-underlying-module']
                name = mod.name
                if mod.name in ABI_SEAMS:
                    name = 'Encore%sSeam' % mod.name.replace('_', '')
                    extra = ['-module-abi-name', ABI_SEAMS[mod.name], '-suppress-warnings']
                run(common + catalyst + noauto + ['-I', work, '-module-name', name, *extra, '-emit-object', *files, '-o', obj])
                target_platform(obj)
                objects.append(obj)
        # Prebuilt baseline objects that do not touch iOS 16 SwiftUI.
        base_objects = []
        for f in base.OBJECTS:
            if not f.startswith('base/'):
                continue
            obj = base.LOCAL / f
            if obj.name in ('override.o', 'sync.o', 'financekit.o', 'marketplace.o', 'ai_next_thunk.o', 'uikit_shim.o', 'fs.o'):
                continue
            if not any(OLD_UI.search(x) for x in nm(obj, '-gjU')):
                base_objects.append(obj)
        # Swift runtime back-deployment (Apple's open-source code, built by scripts/modern/swiftrt/proto).
        rt = ['swift.o', 'observation.o', 'runtime.o', 'bytecode_layouts.o', 'cvw.o', 'packs.o', 'reflection.o', 'lookup.o', 'markers.o']
        for name in rt:
            if (SWIFTRT / name).exists():
                objects.append(SWIFTRT / name)
        # Foundation seam (shims/modern/swift/Foundation): module EncoreFoundationSeam with ABI name Foundation,
        # built by scripts/modern/foundation/build_foundation_seam.py; after the runtime objects it relies on.
        foundation_hidden = []
        if 'Foundation' in READY_PARTS:
            sys.path.insert(0, str(ROOT / 'scripts/modern/foundation'))
            import build_foundation_seam as foundation_seam
            fobjs, _report = foundation_seam.build(work / 'foundation', missing=ROOT / 'build/modern/stage/missing.json', sdk=sdk)
            objects += [Path(o) for o in fobjs]
            fp = work / 'foundation/foundation_private_symbols.txt'
            if fp.exists():
                foundation_hidden = fp.read_text().split()
        provided = set()
        for o in objects + base_objects:
            provided |= set(nm(o, '-gjU'))
        base_objects = [o for o in base_objects if not ui_bound(o, provided)]
        objects += base_objects
        import build_missing
        missing = build_missing.compile_objects(work, modern=True)
        missing = build_missing.without_duplicates(
            missing, set().union(*(build_missing.defined(o) for o in objects if str(o).endswith('.o'))), work)
        objects += missing
        # The UIKit seam objects reference SwiftUI 27 (SwiftUICore) exports on purpose: they are bound to the
        # relinked /usr/lib/encore27 images at load time, never to iOS 16 SwiftUI.
        exempt = {'modern_UIKit.o', 'traits.o'} if uikit_seam else set()
        if 'WidgetKit' in READY_SWIFT:
            exempt.add('modern_WidgetKit.o')     # extensions of SwiftUI types, bound to /usr/lib/encore27 like the UIKit seam
        # Written against the ported SwiftUI (shims/missing/swiftui/ported): bound like the UIKit seam.
        exempt |= {'StoreKitActions.o', 'ContactAccess.o', 'TranslationTask.o'}
        for o in objects:
            if Path(o).name not in exempt and ui_bound(o, provided):
                raise SystemExit('iOS 16 SwiftUI reference in %s' % o)
        # Aliases from aliases.txt whose source is defined here and whose target is not a SwiftUI-family name.
        defined = set()
        for o in objects:
            defined |= set(nm(o, '-gjU'))
        lines = []
        for folder in ('intents', 'mobile'):
            for pair in (SHIMS / folder / 'aliases.txt').read_text().splitlines():
                if not pair.strip():
                    continue
                target, source = pair.split()
                if OLD_UI_REF.search(target) or source not in defined or target in defined:
                    continue
                lines.append(f'.globl {target}\n.set {target}, {source}\n')
        (work / 'aliases.s').write_text(''.join(lines))
        run(['clang', *desktop, '-c', 'aliases.s', '-o', 'aliases.o'])
        objects.append(work / 'aliases.o')
        (work / 'stubs.s').write_text('.text\n')
        reexports = [f'-Wl,-reexport_library,{base.BASE}/rx/libswift{lib}.tbd' for lib in ['CoreGraphics']]
        declarations = Path(os.environ.get('ENCORE_IOS16_TBDS', str(Path(__file__).resolve().parent.parent / 'build/sdk131/ios16_tbds'))).resolve()
        # libswiftNetwork from its real declarations: the Network seam binds NWPathMonitor to it, and a
        # placeholder stub would let the linker resolve those names in the macOS SDK's Network.framework.
        for framework in ('UIKit', 'StoreKit', 'libswiftUIKit.dylib', 'libswiftNetwork.dylib'):
            source = (declarations / (framework + '.tbd')).read_text().replace('arm64-ios', 'arm64-macos')
            decl = work / (framework + '.tbd')
            decl.write_text(source)
            if framework.endswith('.dylib'):
                reexports.append(f'-Wl,-reexport_library,{decl}')
            else:
                objects.append(decl)
        # Hide the runtime objects' helpers, but not Apple's Observation module: here it is the only provider.
        # Desktop auto-link requests (AppKit, pulled in by Catalyst headers) would bind UIKit constants such as
        # NSFontAttributeName to AppKit. Neutralize them in private copies; those names are then looked up
        # at load time and resolve to iOS 16 UIKit.
        patched = []
        for o in objects:
            o = Path(o)
            if o.suffix != '.o':
                patched.append(o)
                continue
            data = bytearray(o.read_bytes())
            if b'AppKit' not in data:
                patched.append(o)
                continue
            ncmds = struct.unpack_from('<I', data, 16)[0]
            off, changed = 32, False
            for _ in range(ncmds):
                cmd, size = struct.unpack_from('<II', data, off)
                if cmd == 0x2D:      # LC_LINKER_OPTION
                    chunk = data[off:off + size]
                    for name in (b'AppKit\0', b'Cocoa\0'):
                        if name in chunk:
                            chunk = chunk.replace(name, name[:-2] + b'X\0')
                            changed = True
                    data[off:off + size] = chunk
                off += size
            if changed:
                copy = work / ('noappkit_' + o.parent.name + '_' + o.name)
                copy.write_bytes(bytes(data))
                patched.append(copy)
            else:
                patched.append(o)
        objects = patched
        # System frameworks can load the stock SwiftUI alongside the modern stack.
        # Flat lookup can then pass a modern EnvironmentValues to the iOS 16 getter.
        # Bind the seam's SwiftUICore references by install name, even in that case.
        core = '/usr/lib/encore27/SwiftUICore.framework/SwiftUICore'
        manifest = ROOT / 'build/modern/manifest.json'
        if uikit_seam:
            core_exports = set(json.loads(manifest.read_text())['exports'][core])
            required = set()
            for obj in objects:
                if obj.suffix == '.o' and any(obj.name.endswith(name) for name in exempt):
                    required.update(nm(obj, '-gju'))
            symbols = sorted(core_exports.intersection(required) - defined)
            if not symbols:
                raise SystemExit('missing SwiftUICore imports for UIKit seam')
            tbd = work / 'EncoreSwiftUICore.tbd'
            tbd.write_text('--- !tapi-tbd\ntbd-version: 4\ntargets: [ arm64-macos ]\n'
                           f"install-name: '{core}'\nexports:\n  - targets: [ arm64-macos ]\n"
                           '    symbols: ' + json.dumps(symbols) + '\n...\n')
            objects.append(tbd)
        private = SWIFTRT / 'private-symbols.txt'
        keep = [l for l in private.read_text().split() if not l.startswith('_$s11Observation')] if private.exists() else []
        keep += foundation_hidden
        (work / 'private-symbols.txt').write_text('\n'.join(keep) + '\n')
        hide = ['-Wl,-unexported_symbols_list,' + str(work / 'private-symbols.txt'),
                '-Wl,-unexported_symbols_list,' + str(SHIMS / 'modern/uikit/Controls_UIKitAttributes.unexport')]
        run(['clang', '-target', 'arm64-apple-macosx14.0', '-isysroot', sdk, '-F', frameworks, '-DENCORE_MODERN',
             '-dynamiclib', '-install_name', INSTALL,
             '-Wl,-undefined,dynamic_lookup', '-Wl,-not_for_dyld_shared_cache', '-Wl,-dead_strip_dylibs', *reexports, *hide,
             # The Network seam's members compile as extension members; Apple declares them in the type.
             *('-Wl,-alias,_$s7Network13NWPathMonitorCAAE%s,_$s7Network13NWPathMonitorC%s' % pair for pair in (
                 ('17makeAsyncIteratorAcAE0F0VyF', '17makeAsyncIteratorAC0F0VyF'), ('8IteratorVMa', '8IteratorVMa'),
                 ('8IteratorVMn', '8IteratorVMn'), ('8IteratorVScIAAMc', '8IteratorVScIAAMc'))),
             '-o', 'compat.dylib', SHIMS / 'runtime/compat.c', SHIMS / 'subviews/Traits.c', 'stubs.s',
             *objects, *base.AUDIO_LINK, '-L' + str(sdk / 'usr/lib/swift'), '-lswiftCore', '-lswiftDispatch', '-lswift_Concurrency', '-lc++'])
        result = work / 'compat.dylib'
        try:
            target_platform(result, device=True)
        except ValueError:
            for o in objects:
                if str(o).endswith('.o'):
                    lc = subprocess.run(['otool', '-l', str(o)], capture_output=True, text=True).stdout
                    if 'AppKit' in lc or 'Cocoa' in lc:
                        print('desktop auto-link in', o)
            nmout = subprocess.run(['nm', '-m', str(result)], capture_output=True, text=True).stdout
            for line in nmout.splitlines():
                if 'from AppKit' in line:
                    print('AppKit import:', line.strip()[:200])
            raise
        base.weaken_flat_imports(result)
        run(['codesign', '-f', '-s', '-', result])
        deps = subprocess.check_output(['otool', '-L', str(result)], text=True)
        if 'SwiftUI.framework' in deps or 'WidgetKit.framework' in deps:
            raise SystemExit('modern compat links iOS 16 SwiftUI/WidgetKit:\n' + deps)
        exports = set(nm(result, '-gjU'))
        # -undefined dynamic_lookup turns a symbol some object forgot to define into a flat lookup that dyld
        # resolves to its "missing symbol called" abort. Library-internal names (C++, Encore helpers) can only
        # come from this library, so any such flat import is a link error.
        flat = sorted(line.split()[-4] if line.rstrip().endswith('(dynamically looked up)') else ''
                      for line in subprocess.run(['nm', '-m', str(result)], capture_output=True,
                                                 text=True).stdout.splitlines()
                      if '(undefined)' in line and 'dynamically looked up' in line)
        flat = [s for s in flat if s]
        if uikit_seam and core_exports.intersection(flat):
            raise SystemExit('ambiguous SwiftUICore bindings: %s' % sorted(core_exports.intersection(flat))[:10])
        (OUT / 'flat-imports.txt').write_text('\n'.join(flat) + '\n')
        internal = [s for s in flat if s.startswith(('__Z', '_encore', '_Encore', '_enc_', '_$s8StoreKit'))
                    or s.endswith(('$DARWIN_EXTSN', '$UNIX2003', '$INODE64'))]   # macOS-only variants
        if internal:
            raise SystemExit('unbound internal or StoreKit symbols: %s' % internal[:20])
        # SwiftUI-family names are only wrong here if a ported SwiftUI library also exports them (the UIKit
        # seam defines UIKit 27's SwiftUI-named protocols on purpose). $ld$ entries are linker markers.
        ported = set()
        manifest = ROOT / 'build/modern/manifest.json'
        if manifest.exists():
            for path, names in json.loads(manifest.read_text())['exports'].items():
                if path.startswith('/usr/lib/encore27/'):
                    ported |= set(names)
        bad = sorted(s for s in exports if OLD_UI.search(s) and not s.startswith('$ld$') and s in ported)
        if bad:
            raise SystemExit('modern compat duplicates ported SwiftUI exports: %s' % bad[:10])
        print(sha256(result.read_bytes()).hexdigest(), len(exports), 'exports')
        result.replace(OUT / 'EncoreModern16.dylib')


if __name__ == '__main__':
    sys.exit(main())

#!/usr/bin/env python3
"""Compile shims/missing: the functions apps call without checking that iOS 16 lacks (scripts/crash_risk.py).

compile_objects(work, modern) returns the objects for EncoreApps16, or for EncoreModern16 (modern=True), which
takes only what is not written against iOS 16's SwiftUI. build_local_compat.py and build_modern_compat.py link them.
"""
import subprocess
from pathlib import Path

from apple_platform import target_platform

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / 'shims/missing'


def compile_objects(work, modern=False):
    work = Path(work) / 'missing'
    work.mkdir(exist_ok=True)
    sdk = subprocess.check_output(['xcrun', '--show-sdk-path'], text=True).strip()
    ios = sdk + '/System/iOSSupport'
    swift = ['xcrun', 'swiftc', '-sdk', sdk, '-O', '-whole-module-optimization', '-enable-library-evolution',
             '-parse-as-library', '-target-cpu', 'apple-a11']
    cat = ['-target', 'arm64-apple-ios16.0-macabi', '-F', ios + '/System/Library/Frameworks', '-I', ios + '/usr/include',
           '-Xfrontend', '-disable-autolink-framework', '-Xfrontend', 'AppKit']
    desk = ['-target', 'arm64-apple-macosx13.0']
    clang = ['xcrun', 'clang', '-isysroot', sdk, '-mcpu=apple-a11', '-O2', '-Wno-deprecated-declarations',
             '-Wno-unguarded-availability-new', '-Wno-nullability-completeness']
    ccat = clang + ['-target', 'arm64-apple-ios16.0-macabi', '-iframework', ios + '/System/Library/Frameworks']
    cdesk = clang + ['-target', 'arm64-apple-macosx14.0']
    objects = []

    def run(args):
        subprocess.run([str(a) for a in args], cwd=work, check=True)

    def done(name, catalyst):
        path = work / name
        if catalyst:
            target_platform(path)
        objects.append(path)

    def c(source, flags=ccat, catalyst=True, arc=False, name=None):
        name = name or Path(source).stem + '.o'
        extra = ['-fobjc-arc', '-fblocks'] if arc or str(source).endswith('.m') else []
        run(flags + extra + ['-c', SRC / source, '-o', name])
        done(name, catalyst)

    def sw(module, sources, name, abi=None, flags=cat, extra=()):
        run(swift + flags + list(extra) + ['-I', work, '-module-name', module]
            + (['-Xfrontend', '-module-abi-name', '-Xfrontend', abi] if abi else [])
            + ['-emit-object', *[SRC / s for s in sources], '-o', name])
        done(name, flags is cat)

    def module(name, source, abi, flags=cat, header=None):
        run(swift + flags + ['-module-name', name, '-Xfrontend', '-module-abi-name', '-Xfrontend', abi]
            + (['-import-objc-header', str(SRC / header)] if header else [])
            + ['-emit-module', '-emit-module-path', name + '.swiftmodule', str(source)])

    noauto = ['-Xfrontend', '-disable-autolink-frameworks']
    checks_off = ['-Xfrontend', '-disable-availability-checking']

    # ---- runtime ------------------------------------------------------------------------------------------------
    for source, mod, abi in (('CodableInt128', 'EncoreCodable128', 'Swift'), ('ExecutorDefaults', 'EncoreExecutors', 'Swift'),
                             ('StdlibInternals', 'EncoreStdlibInternals', None), ('CurrencyNotation', 'EncoreCurrency', None)):
        sw(mod, ['runtime/%s.swift' % source], source + '.o', abi, extra=noauto + checks_off)
    sw('EncoreVDSP', ['runtime/VDSPStatistics.swift'], 'VDSPStatistics.o', extra=checks_off)
    for source in ('Descriptors.s', 'ExecutorWitness.c', 'DeinitOnExecutor.c', 'SymbolTransitions.m'):
        c('runtime/' + source, cdesk, False)
    run(swift + cat + noauto + checks_off + ['-module-name', 'CoreGraphics', '-Xfrontend', '-import-underlying-module',
                                             '-emit-object', SRC / 'runtime/CGSizeHashable.swift', '-o', 'CGSize.all.o'])
    target_platform(work / 'CGSize.all.o')
    run(['ld', '-r', '-arch', 'arm64', '-exported_symbol', '_$sSo6CGSizeVSH12CoreGraphicsMc', 'CGSize.all.o', '-o', 'CGSize.o'])
    objects.append(work / 'CGSize.o')
    if not modern:      # the newer stack already carries these from its own runtime objects
        c('runtime/PreviewLayout.c', cdesk, False)
        proto = ROOT / 'scripts/modern/swiftrt/proto'
        rt = ROOT / 'build/modern/swiftrt/swift-6.4.2'
        run(['clang++', '-std=c++17', '-O2', '-fno-exceptions', '-fno-rtti', '-target', 'arm64-apple-macosx14.0',
             '-mcpu=apple-a11', '-isysroot', sdk, '-I', proto / 'gen', '-I', rt / 'include', '-I', rt / 'stdlib/public/SwiftShims',
             '-I', rt / 'stdlib/public/runtime', '-I', rt / 'stdlib/include', '-DSWIFT_RUNTIME_STDLIB_INTERNAL',
             '-DSWIFT_TARGET_LIBRARY_NAME=swiftRuntimeCore', '-D__SWIFT_CURRENT_DYLIB=swiftCore', '-DNDEBUG',
             '-fvisibility=hidden', '-c', SRC / 'runtime/VariadicGenerics.cpp', '-o', 'VariadicGenerics.o'])
        objects.append(work / 'VariadicGenerics.o')

    # ---- UIKit and friends --------------------------------------------------------------------------------------
    for source in ('Constants', 'Traits', 'UIKitClasses', 'AVClasses', 'ServiceClasses'):
        c('uikit/%s.m' % source)
    c('uikit/Aliases.s', clang + desk, False, name='uikit-aliases.o')
    if not modern:      # EncoreModern16 has its own picker initializer and delegate (runtime/PhotosPicker.m)
        module('EncorePhotosUI', SRC / 'uikit/stub/PhotosUIStub.swift', 'EncorePhotosUI', header='uikit/PhotosUISeam.h')
        run(swift + cat + ['-I', work, '-module-name', 'EncorePhotosUIAdditions', '-import-objc-header', SRC / 'uikit/PhotosUISeam.h',
                           '-emit-object', SRC / 'uikit/PhotosUIAdditions.swift', '-o', 'PhotosUIAdditions.o'])
        done('PhotosUIAdditions.o', True)
    module('EncoreTraitStub', SRC / 'uikit/stub/TraitStub.swift', 'UIKit', desk, 'uikit/UIKitSeam.h')
    run(swift + desk + ['-I', work, '-module-name', 'UIKitSeam', '-Xfrontend', '-module-abi-name', '-Xfrontend', 'UIKit',
                        '-import-objc-header', SRC / 'uikit/UIKitSeam.h', '-emit-object', SRC / 'uikit/UIKitSwift.swift', '-o', 'UIKitSwift.o'])
    done('UIKitSwift.o', False)
    sw('EncoreUIKitOverlay', ['uikit/UIKitOverlay.swift'], 'UIKitOverlay.o')
    sw('EncoreStoreKitAdditions', ['uikit/StoreKitAdditions.swift'], 'StoreKitAdditions.o')
    sw('AccessibilityNotificationSeam', ['uikit/AccessibilityNotifications.swift'], 'AccessibilityNotifications.o', 'Accessibility', desk)
    sw('AccessibilityAttributeSeam', ['uikit/AccessibilityAttributes.swift'], 'AccessibilityAttributes.o', 'Accessibility', desk)
    module('NetworkStub', ROOT / 'shims/modern/stubs/Network/Stub.swift', 'Network')
    sw('NetworkSeam', ['uikit/NetworkPathSequence.swift'], 'NetworkPathSequence.o', 'Network')
    for source, mod, abi in (('PassKit', 'PassKitSeam', 'PassKit'), ('Photos', 'PhotosSeam', 'Photos')):
        sw(mod, ['uikit/%sAdditions.swift' % source], source + 'Additions.o', abi, desk,
           ('-import-objc-header', str(SRC / ('uikit/%sSeam.h' % source))))

    # ---- SwiftUI ------------------------------------------------------------------------------------------------
    if modern:          # only what is written against the ported SwiftUI
        for source, mod, abi in (('StoreKitActions', 'EncoreStoreKitPorted', '_StoreKit_SwiftUI'),
                                 ('ContactAccess', 'EncoreContactsPorted', 'ContactsUI'),
                                 ('TranslationTask', 'EncoreTranslationPorted', '_Translation_SwiftUI')):
            sw(mod, ['swiftui/ported/%s.swift' % source], source + '.o', abi)
    else:
        sw('EncoreSwiftUIMissing', ['swiftui/%s.swift' % n for n in ('Keyframes', 'Animators', 'Scrolling', 'Shaders', 'Styles',
                                    'TextLayout', 'Modifiers', 'Conformances')], 'swiftui.o', 'SwiftUI')
        sw('EncoreWidgetKitMissing', ['swiftui/Controls.swift'], 'widgetkit.o', 'WidgetKit')
        sw('EncoreMapKitMissing', ['swiftui/MapKitContent.swift'], 'mapkit.o', '_MapKit_SwiftUI')
        sw('EncoreStoreKitMissing', ['swiftui/StoreKitSubscriptions.swift'], 'storekit.o', '_StoreKit_SwiftUI')
        c('swiftui/Symbols.s', clang + desk, False, name='swiftui-symbols.o')
        c('swiftui/Styles.s', clang + desk, False, name='swiftui-styles.o')
        c('swiftui/WitnessTables.c')
        c('swiftui/UIKitGaps.m')
        (work / 'swiftui-aliases.s').write_text(''.join(
            '.globl %s\n.set %s, %s\n' % (t, t, s) for t, s in
            (line.split() for line in (SRC / 'swiftui/aliases.txt').read_text().splitlines() if line.strip())))
        run(clang + desk + ['-c', 'swiftui-aliases.s', '-o', 'swiftui-aliases.o'])
        objects.append(work / 'swiftui-aliases.o')

    # ---- other frameworks ---------------------------------------------------------------------------------------
    sw('EncoreVisionSeam', ['frameworks/Vision.swift'], 'Vision.o', 'Vision',
       extra=('-import-objc-header', str(SRC / 'frameworks/VisionBridge.h')))
    sw('EncoreHPKE', ['frameworks/HPKE.swift'], 'HPKE.o', 'CryptoKit')
    sw('EncoreTranslationSeam', ['frameworks/Translation.swift'], 'Translation.o', 'Translation')
    sw('EncoreRoomPlanSeam', ['frameworks/RoomPlan.swift'], 'RoomPlan.o', 'RoomPlan', extra=noauto)
    sw('EncoreAuthSeam', ['frameworks/AuthenticationServices.swift'], 'AuthenticationServices.o', 'AuthenticationServices',
       extra=('-import-objc-header', str(SRC / 'frameworks/AuthenticationServices.h')))
    sw('EncoreAppIntentsAdditions', ['frameworks/AppIntents.swift'], 'AppIntents.o', 'AppIntents')
    for source in ('VisionBridge.m', 'RoomPlanView.c', 'AuthenticationServicesCompat.m'):
        c('frameworks/' + source, arc=True)
    c('frameworks/RoomPlan.s', name='RoomPlanAliases.o')
    c('frameworks/AppIntentsResolvers.s')
    if not modern:      # EncoreModern16 links the fuller type-name lookup (swiftrt/proto/lookup.cpp)
        c('frameworks/AppIntentsLookup.c')
        for framework in ('MapKit', '_MapKit_SwiftUI'):
            stub = work / (framework + '.tbd')
            stub.write_text((ROOT / 'build/sdk131/ios16_tbds' / (framework + '.tbd')).read_text().replace('arm64-ios', 'arm64-macos'))
            objects.append(stub)
        # On iOS these live in UIFoundation; the Mac SDK the link runs against would bind them to AppKit.
        tbd = work / 'EncoreUIFoundation.tbd'
        tbd.write_text("--- !tapi-tbd\ntbd-version: 4\ntargets: [ arm64-macos ]\n"
                       "install-name: '/System/Library/PrivateFrameworks/UIFoundation.framework/UIFoundation'\n"
                       "exports:\n  - targets: [ arm64-macos ]\n    objc-classes: [ UIFont, UIFontDescriptor ]\n...\n")
        objects.append(tbd)
    return objects


def defined(obj):
    """Strong exported definitions: weak ones (specialised metadata and the like) coalesce by themselves, and hidden
    ones must stay as they are, since another object of the same group may call them."""
    out = subprocess.run(['nm', '-gUm', str(obj)], capture_output=True, text=True).stdout.splitlines()
    return {line.split()[-1] for line in out
            if ' external ' in line and ' weak ' not in line and 'private external' not in line}


def without_duplicates(objects, taken, work):
    """The objects with every symbol in `taken` (or defined by an earlier one) made local, so both link."""
    taken, result = set(taken), []
    for obj in objects:
        if obj.suffix != '.o':
            result.append(obj)
            continue
        names = defined(obj)
        duplicate = names & taken
        if duplicate:
            listing = Path(work) / (obj.stem + '.hide')
            listing.write_text('\n'.join(sorted(duplicate)) + '\n')
            hidden = Path(work) / (obj.stem + '.unique.o')
            subprocess.run(['ld', '-r', '-arch', 'arm64', '-unexported_symbols_list', str(listing), str(obj), '-o', str(hidden)],
                           check=True)
            print('  %s: %d symbols already provided' % (obj.name, len(duplicate)))
            obj = hidden
        taken |= names
        result.append(obj)
    return result

#!/usr/bin/env python3
"""Build the EncoreModern libraries: iOS 27 cache images relinked as standalone dylibs, with every
import iOS 16 lacks redirected to the compat library or weak-linked by scripts/rewrite_app.py.

  build_modern.py [--images NAME ...] [--deploy]

Output: build/modern/out/encore27/<Name>.dylib (signed). With --deploy they are installed on the phone as
/usr/lib/encore27/<Name>.framework/<Name> (with the iOS 27 framework's resources) or /usr/lib/encore27/<Name>.dylib. Apps load them once their SwiftUI imports are pointed there.
"""
import argparse
import hashlib
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
sys.path.insert(0, str(HERE / 'relink27'))
sys.path.insert(0, str(ROOT / 'scripts'))
import dsc  # noqa: E402
import macho  # noqa: E402
import relink27  # noqa: E402
import rewrite_app  # noqa: E402

PREFIX = '/usr/lib/encore27'
# (name, install path in the iOS 27 cache)
IMAGES = [
    ('AttributeGraph', '/System/Library/PrivateFrameworks/AttributeGraph.framework/AttributeGraph'),
    ('SwiftUICore', '/System/Library/Frameworks/SwiftUICore.framework/SwiftUICore'),
    ('SwiftUI', '/System/Library/Frameworks/SwiftUI.framework/SwiftUI'),
    # in-process dependencies (docs/modern/inventory.md: port closure)
    ('RenderBox', '/System/Library/PrivateFrameworks/RenderBox.framework/RenderBox'),
    ('CoreTransferable', '/System/Library/Frameworks/CoreTransferable.framework/CoreTransferable'),
    ('DeveloperToolsSupport', '/System/Library/Frameworks/DeveloperToolsSupport.framework/DeveloperToolsSupport'),
    ('Symbols', '/System/Library/Frameworks/Symbols.framework/Symbols'),
    ('AtomicsInternal', '/System/Library/PrivateFrameworks/AtomicsInternal.framework/AtomicsInternal'),
    ('CollectionsInternal', '/System/Library/PrivateFrameworks/CollectionsInternal.framework/CollectionsInternal'),
    ('Gestures', '/System/Library/PrivateFrameworks/Gestures.framework/Gestures'),
    ('TextAnimationSupport', '/System/Library/PrivateFrameworks/TextAnimationSupport.framework/TextAnimationSupport'),
    ('DesignLibrary', '/System/Library/PrivateFrameworks/DesignLibrary.framework/DesignLibrary'),
    ('UIIntelligenceSupport', '/System/Library/PrivateFrameworks/UIIntelligenceSupport.framework/UIIntelligenceSupport'),
    ('libswiftSynchronization', '/usr/lib/swift/libswiftSynchronization.dylib'),
    ('libswift_Builtin_float', '/usr/lib/swift/libswift_Builtin_float.dylib'),
    ('libswift_DarwinFoundation1', '/usr/lib/swift/libswift_DarwinFoundation1.dylib'),
    ('libswift_DarwinFoundation2', '/usr/lib/swift/libswift_DarwinFoundation2.dylib'),
    ('libswiftsys_time', '/usr/lib/swift/libswiftsys_time.dylib'),
    # SwiftUI overlays: iOS 16's versions require iOS 16's View and reject the ported one.
    ('_PhotosUI_SwiftUI', '/System/Library/Frameworks/_PhotosUI_SwiftUI.framework/_PhotosUI_SwiftUI'),
    ('_StoreKit_SwiftUI', '/System/Library/Frameworks/_StoreKit_SwiftUI.framework/_StoreKit_SwiftUI'),
    ('_AuthenticationServices_SwiftUI', '/System/Library/Frameworks/_AuthenticationServices_SwiftUI.framework/_AuthenticationServices_SwiftUI'),
    ('_QuickLook_SwiftUI', '/System/Library/Frameworks/_QuickLook_SwiftUI.framework/_QuickLook_SwiftUI'),
    ('_SpriteKit_SwiftUI', '/System/Library/Frameworks/_SpriteKit_SwiftUI.framework/_SpriteKit_SwiftUI'),
    ('_AVKit_SwiftUI', '/System/Library/Frameworks/_AVKit_SwiftUI.framework/_AVKit_SwiftUI'),
    ('_MapKit_SwiftUI', '/System/Library/Frameworks/_MapKit_SwiftUI.framework/_MapKit_SwiftUI'),
    ('_SceneKit_SwiftUI', '/System/Library/Frameworks/_SceneKit_SwiftUI.framework/_SceneKit_SwiftUI'),
    ('_MusicKit_SwiftUI', '/System/Library/Frameworks/_MusicKit_SwiftUI.framework/_MusicKit_SwiftUI'),
    ('_PassKit_SwiftUI', '/System/Library/Frameworks/_PassKit_SwiftUI.framework/_PassKit_SwiftUI'),
    ('_AppIntents_SwiftUI', '/System/Library/Frameworks/_AppIntents_SwiftUI.framework/_AppIntents_SwiftUI'),
    ('_WebKit_SwiftUI', '/System/Library/Frameworks/_WebKit_SwiftUI.framework/_WebKit_SwiftUI'),
    ('Charts', '/System/Library/Frameworks/Charts.framework/Charts'),
    ('PhotosSwiftUICore', '/System/Library/PrivateFrameworks/PhotosSwiftUICore.framework/PhotosSwiftUICore'),
    # SwiftData and what it needs. SwiftData 27 is written against CoreData 27 (new classes, result types and
    # behaviour), so CoreData is ported with it; see CONDITIONAL below.
    ('ReflectionInternal', '/System/Library/PrivateFrameworks/ReflectionInternal.framework/ReflectionInternal'),
    ('RuntimeInternal', '/System/Library/PrivateFrameworks/RuntimeInternal.framework/RuntimeInternal'),
    ('CoreData', '/System/Library/Frameworks/CoreData.framework/CoreData'),
    ('SwiftData', '/System/Library/Frameworks/SwiftData.framework/SwiftData'),
    ('_SwiftData_SwiftUI', '/System/Library/Frameworks/_SwiftData_SwiftUI.framework/_SwiftData_SwiftUI'),
]
# Ports that only the listed images (and apps that import one of them) use. Everything else, including the ported
# SwiftUI, keeps iOS 16's copy: {ported image: images that bind to it}.
CONDITIONAL = {'CoreData': ('SwiftData', '_SwiftData_SwiftUI')}
STAGE = ROOT / 'build' / 'modern' / 'stage' / 'encore27'
CACHE = ROOT / 'build' / 'modern' / 'relink-cache'
OUT = ROOT / 'build' / 'modern' / 'out'
PHONE = ROOT / 'local' / 'takeover' / 'phone'
COMPAT = '/usr/lib/EncoreModern16.dylib'
COMPAT_LIB = ROOT / 'build' / 'modern' / 'compat' / 'EncoreModern16.dylib'


def install_path(name, orig):
    """Frameworks install as bundles (/usr/lib/encore27/<Name>.framework/<Name>) so that Bundle(for:) and
    bundle-relative lookups find their iOS 27 resources; plain libraries keep <Name>.dylib."""
    if '.framework/' in orig:
        return '%s/%s.framework/%s' % (PREFIX, name, name)
    return '%s/%s.dylib' % (PREFIX, name)


# The iOS 27 root filesystem on the phone (resources of the ported frameworks are copied from it).
IOS27_ROOT = '/var/ios27/root'


def ios16_cache_images():
    p = Path(str(Path(__file__).resolve().parent.parent.parent / 'build/sdk131/ios16_tbds')) / '_cache_images.txt'
    return set(p.read_text().split()) if p.exists() else set()


def retarget_shaders(bundle):
    """iOS 27's shader libraries are MSL 3.1-4.1; iOS 16 compiles up to 3.0 (retarget_metallib.py)."""
    import retarget_metallib
    for path in subprocess.check_output([str(PHONE), 'find %s -name "*.metallib" -type f' % bundle], text=True).split():
        data, report = retarget_metallib.retarget_bytes(subprocess.check_output([str(PHONE), 'cat %s' % path]))
        if data is None:
            continue
        subprocess.run([str(PHONE), 'cat > %s.new && chmod 644 %s.new && mv -f %s.new %s' % (path, path, path, path)],
                       input=data, check=True)
        print('retargeted', len(report['converted']), 'shaders in', path,
              '(%d left)' % len(report['failed']) if report['failed'] else '')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--images', nargs='*', help='subset of image names to build')
    ap.add_argument('--deploy', action='store_true')
    ap.add_argument('--no-phone-check', action='store_true')
    a = ap.parse_args()
    images = [im for im in IMAGES if not a.images or im[0] in a.images]
    path_map = {orig: install_path(name, orig) for name, orig in IMAGES}
    conditional = [{'when': [orig for name, orig in IMAGES if name in users],
                    'map': {orig: path_map.pop(orig) for name, orig in IMAGES if name == port}}
                   for port, users in CONDITIONAL.items()]

    def map_for(image):
        out = dict(path_map)
        for c in conditional:
            if dict(IMAGES)[image] in c['when'] or image in CONDITIONAL:
                out.update(c['map'])
        return out
    # Libraries the modern compat library provides (Apple's Observation module is built into it).
    for lib in ('/usr/lib/swift/libswiftObservation.dylib',):
        path_map[lib] = COMPAT
    compat_exports = set(subprocess.check_output(['nm', '-gjU', str(COMPAT_LIB)], text=True).split())
    ported_exports = {}
    cache = dsc.Cache(dsc.IOS27)
    for name, orig in IMAGES:
        ported_exports[install_path(name, orig)] = set(cache.by_path[orig].exports())

    nl = json.loads((ROOT / 'build/modern/inventory/ios16_never_load.json').read_text())
    never_load = set(x if isinstance(x, str) else x.get('path') for x in (nl if isinstance(nl, list) else
                     [y for v in nl.values() if isinstance(v, list) for y in v] or list(nl)))
    # What rewritten apps need to know: which dependency paths move, and what the new ones export.
    (ROOT / 'build' / 'modern').mkdir(parents=True, exist_ok=True)
    manifest = {'map': path_map, 'conditional': conditional, 'exports': {}}
    for name, orig in IMAGES:
        ex = set(ported_exports[install_path(name, orig)])
        manifest['exports'][install_path(name, orig)] = sorted(ex)
    manifest['exports'][COMPAT] = sorted(compat_exports)
    # SwiftUI re-exports SwiftUICore: binds against SwiftUI resolve in either.
    # (manifest.json is written once the skipped images are known, below.)
    if STAGE.exists():
        shutil.rmtree(STAGE)
    STAGE.mkdir(parents=True)
    reports = {}
    skipped = set()
    code_hash = hashlib.sha256(b''.join((HERE / 'relink27' / f).read_bytes()
                                        for f in ('relink27.py', 'dsc.py', 'codescan.py'))).hexdigest()
    for name, orig in images:
        out = STAGE / ('%s.dylib' % name)
        image_map = map_for(name)
        key = hashlib.sha256(json.dumps([code_hash, orig, sorted(image_map.items()), sorted(never_load)]).encode()).hexdigest()[:20]
        cached = CACHE / ('%s-%s' % (name, key))
        if (cached.with_suffix('.dylib')).exists():
            shutil.copy(cached.with_suffix('.dylib'), out)
            reports[name] = json.loads(cached.with_suffix('.json').read_text())
            print('%-16s (cached) %s' % (name, json.dumps(reports[name])), flush=True)
            continue
        if cached.with_suffix('.skip').exists():
            print('%-16s SKIPPED (cached)' % name, flush=True)
            skipped.add(name)
            continue
        try:
            R = relink27.Relinker(cache, orig, install_path(name, orig), image_map, never_load).run().emit(str(out))
        except SystemExit as e:
            CACHE.mkdir(parents=True, exist_ok=True)
            cached.with_suffix('.skip').write_text(str(e))
            # cannot be emitted standalone (e.g. no header room): leave it out; its imports stay weak
            print('%-16s SKIPPED: %s' % (name, e), flush=True)
            skipped.add(name)
            continue
        reports[name] = dict(R.report, problems=len(R.problems))
        CACHE.mkdir(parents=True, exist_ok=True)
        shutil.copy(out, cached.with_suffix('.dylib'))
        cached.with_suffix('.json').write_text(json.dumps(reports[name]))
        (STAGE.parent / ('%s.problems.json' % name)).write_text(json.dumps(R.problems))
        print('%-16s %s' % (name, json.dumps(reports[name])), flush=True)

    skipped_paths = {install_path(n, o) for n, o in IMAGES if n in skipped}
    if skipped:
        images = [im for im in images if im[0] not in skipped]
        for name, orig in IMAGES:
            if name in skipped:
                # Not ported standalone: apps bind its names through the compat library (stand-ins).
                manifest['exports'].pop(path_map.get(orig), None)
                path_map.pop(orig, None)
                manifest['map'][orig] = COMPAT
                ported_exports.pop(install_path(name, orig), None)
        print('skipped:', sorted(skipped))
    (ROOT / 'build' / 'modern' / 'manifest.json').write_text(json.dumps(manifest))
    # What iOS 16 lacks, per provider leaf (the form rewrite_app.py expects).
    cached16 = ios16_cache_images()
    missing, unavailable, unknown = {}, set(), set()
    for name, _ in images:
        info = macho.parse_imports((STAGE / ('%s.dylib' % name)).read_bytes())
        for ent in info['entries']:
            lib = ent['libpath']
            if not lib:
                continue
            if lib in skipped_paths:
                lib = COMPAT          # remapped below with --map-dylib
            leaf = macho.lib_leaf(lib)
            if lib == COMPAT:
                if ent['name'] not in compat_exports:
                    missing.setdefault(leaf, set()).add(ent['name'])
                continue
            if lib.startswith(PREFIX):
                if ent['name'] not in ported_exports.get(lib, set()):
                    missing.setdefault(leaf, set()).add(ent['name'])
                continue
            exp = rewrite_app.ios16_exports(lib)
            if exp:
                if ent['name'] not in exp:
                    missing.setdefault(leaf, set()).add(ent['name'])
            elif cached16 and lib not in cached16 and not lib.startswith('/usr/lib/lib'):
                # (the cache list omits some /usr/lib libraries the phone has, e.g. libsqlite3: ask the phone)
                unavailable.add(leaf)
                missing.setdefault(leaf, set()).add(ent['name'])
            else:
                unknown.add((lib, ent['name']))
    if unknown and not a.no_phone_check:
        payload = ''.join('%s\t%s\n' % u for u in sorted(unknown)).encode()
        r = subprocess.run([str(PHONE), '/usr/local/bin/encore-symbol-check'], input=payload,
                           capture_output=True)
        absent = {}
        for line in r.stdout.decode().splitlines():
            parts = line.split('\t')
            if len(parts) == 2:
                missing.setdefault(macho.lib_leaf(parts[0]), set()).add(parts[1])
                absent.setdefault(parts[0], set()).add(parts[1])
        for lib, names in absent.items():
            if lib.startswith('/usr/lib/lib') and names >= {n for l, n in unknown if l == lib}:
                unavailable.add(macho.lib_leaf(lib))      # nothing of it loads: the library itself is missing
        print('phone checked %d imports without export lists' % len(unknown))
    work = STAGE.parent
    (work / 'missing.json').write_text(json.dumps({k: sorted(v) for k, v in sorted(missing.items())}, indent=1))
    (work / 'unavailable.json').write_text(json.dumps(sorted(unavailable), indent=1))
    (work / 'overlay.json').write_text('{}')
    print('missing on iOS 16: %d symbols in %d libraries; unavailable libraries: %s'
          % (sum(len(v) for v in missing.values()), len(missing), sorted(unavailable)))

    if OUT.exists():
        shutil.rmtree(OUT)
    OUT.mkdir(parents=True)
    forced = work / 'modern-forced.txt'
    common = (ROOT / 'shims/mobile/forced.txt').read_text()
    forced.write_text(common.rstrip() + '\n_swift_getWitnessTable\n'
                      '_dyld_program_sdk_at_least\n_dyld_program_minos_at_least\n')     # shims/modern/runtime/LinkedOn.c
    cmd = [sys.executable, '-B', str(ROOT / 'scripts' / 'rewrite_app.py'), str(STAGE), str(OUT),
           '--compat', COMPAT,
           '--compat-lib', str(COMPAT_LIB),
           '--catalog', str(ROOT / 'build' / 'sdk' / 'SDK16.tsv'),
           '--missing', str(work / 'missing.json'),
           '--overlay', str(work / 'overlay.json'),
           '--unavailable', str(work / 'unavailable.json'),
           '--forced', str(forced),
           '--no-sign', '--stand-in-any', '--report', str(work / 'rewrite-report.json')]
    for path in sorted(skipped_paths):
        cmd += ['--map-dylib', '%s=%s' % (path, COMPAT)]   # images that could not be ported standalone
    r = subprocess.run(cmd, capture_output=True, text=True)
    print(r.stdout[-3000:], r.stderr[-3000:])
    if r.returncode:
        raise SystemExit('rewrite failed')
    built = OUT / 'encore27'
    for name, _ in images:
        f = built / ('%s.dylib' % name)
        s = subprocess.run(['codesign', '-f', '-s', '-', str(f)], capture_output=True, text=True)
        print('signed', f.name, s.returncode, s.stderr.strip()[-200:])
    if a.deploy:
        subprocess.run([str(PHONE), 'mkdir -p %s' % PREFIX], check=True)
        with open(COMPAT_LIB, 'rb') as fh:
            subprocess.run([str(PHONE), 'cat > %s.new && chmod 755 %s.new && mv -f %s.new %s' % (COMPAT, COMPAT, COMPAT, COMPAT)],
                           stdin=fh, check=True)
        print('deployed', COMPAT)
        for name in ('linked-on', 'show-jailbreak'):      # per-app switches: LinkedOn.c, JailbreakHiding.m
            apps = (ROOT / ('shims/modern/%s.txt' % name)).read_text().split()
            subprocess.run([str(PHONE), 'rm -rf {0}; mkdir -p {0} && cd {0} && touch {1}'.format(
                PREFIX + '/' + name, ' '.join(apps))], check=True)
        for name, orig in images:
            f = built / ('%s.dylib' % name)
            dest = install_path(name, orig)
            if '.framework/' in orig:
                # Bundle: the iOS 27 framework's resources (Info.plist, loctables, lproj, asset catalogs), minus its
                # binary and signature, then the relinked binary.
                src = IOS27_ROOT + orig.rsplit('/', 1)[0]
                bundle = dest.rsplit('/', 1)[0]
                subprocess.run([str(PHONE), 'mkdir -p %s && if [ -d %s ]; then cd %s && for e in *; do '
                                '[ "$e" = %s ] || [ "$e" = _CodeSignature ] || cp -R "$e" %s/; done; fi'
                                % (bundle, src, src, name, bundle)], check=True)
                retarget_shaders(bundle)
            with open(f, 'rb') as fh:
                subprocess.run([str(PHONE), 'cat > %s.new && mv -f %s.new %s && chmod 755 %s'
                                % (dest, dest, dest, dest)], stdin=fh, check=True)
            print('deployed', name, '->', dest)
    # Backports that are not relinked from the cache; they join the manifest written above.
    import install_tipkit
    install_tipkit.install(a.deploy)


if __name__ == '__main__':
    main()

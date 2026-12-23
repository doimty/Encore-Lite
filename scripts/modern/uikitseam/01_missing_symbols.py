#!/usr/bin/env python3
"""List symbols that SwiftUI/SwiftUICore 27 import from a library (default UIKit)
and that the iOS 16 provider does not export.

Inputs : /tmp/h27/x/{SwiftUI,SwiftUICore}  (extracted iOS 27 images)
         iOS 16 export tables via scripts/rewrite_app.py ios16_exports (tbd based)
Outputs: build/modern/uikitseam/missing_<lib>.tsv   kind \t symbol \t demangled \t importer
         build/modern/uikitseam/present_<lib>.txt   imports that iOS 16 does export

    python3 scripts/modern/uikitseam/01_missing_symbols.py [UIKit|QuartzCore|CoreText|UIFoundation|Foundation]
"""
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'scripts'))
import rewrite_app as r  # noqa: E402

OUT = ROOT / 'build/modern/uikitseam'
IMAGES = {'SwiftUI': '/tmp/h27/x/SwiftUI', 'SwiftUICore': '/tmp/h27/x/SwiftUICore'}
PATHS = {
    # iOS 16 keeps the Swift overlay of a framework in /usr/lib/swift/libswift<Name>.dylib; iOS 27 folded it into the
    # framework itself, so a `from UIKit` Swift symbol can be satisfied by the overlay dylib on iOS 16.
    'UIKit': ['/System/Library/Frameworks/UIKit.framework/UIKit',
              '/System/Library/PrivateFrameworks/UIKitCore.framework/UIKitCore',
              '/usr/lib/swift/libswiftUIKit.dylib'],
    'QuartzCore': ['/System/Library/Frameworks/QuartzCore.framework/QuartzCore',
                   '/usr/lib/swift/libswiftQuartzCore.dylib'],
    'CoreText': ['/System/Library/Frameworks/CoreText.framework/CoreText'],
    'UIFoundation': ['/System/Library/PrivateFrameworks/UIFoundation.framework/UIFoundation'],
    'Foundation': ['/System/Library/Frameworks/Foundation.framework/Foundation',
                   '/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation',
                   '/usr/lib/swift/libswiftFoundation.dylib', '/usr/lib/swift/libswiftCoreFoundation.dylib',
                   '/usr/lib/swift/libswiftObjectiveC.dylib'],
}

IMPORT = re.compile(r'\((?:undefined|prebound undefined)\)\s+(weak )?external (\S+) \(from (\w+)\)')


def kind_of(sym):
    if sym.startswith('_OBJC_CLASS_$_'):
        return 'objc-class'
    if sym.startswith('_OBJC_METACLASS_$_'):
        return 'objc-metaclass'
    if sym.startswith('_OBJC_EHTYPE_$_'):
        return 'objc-ehtype'
    if sym.startswith('_$s') or sym.startswith('__$s'):
        return 'swift'
    if sym.startswith('_$S') or sym.startswith('_$sSo'):
        return 'swift'
    return 'c'


def demangle(symbols):
    names = [s[1:] if s.startswith('_$s') or s.startswith('__$s') else s for s in symbols]
    names = [s[1:] if s.startswith('_') and s[1:2] == '$' else s for s in names]
    swift = [s for s in symbols if kind_of(s) == 'swift']
    out = {}
    if swift:
        p = subprocess.run(['xcrun', 'swift-demangle', '--compact'], input='\n'.join(s[1:] for s in swift),
                           capture_output=True, text=True)
        for s, d in zip(swift, p.stdout.splitlines()):
            out[s] = d
    return out


def main():
    lib = sys.argv[1] if len(sys.argv) > 1 else 'UIKit'
    exports = set()
    for p in PATHS[lib]:
        exports |= r.ios16_exports(p)
    rows = {}
    for img, path in IMAGES.items():
        text = subprocess.run(['nm', '-m', '-u', path], capture_output=True, text=True).stdout
        for line in text.splitlines():
            m = IMPORT.search(line)
            if not m or m.group(3) != lib:
                continue
            weak, sym = bool(m.group(1)), m.group(2)
            rows.setdefault(sym, {'importers': set(), 'weak': weak})['importers'].add(img)
    # objc class imports appear in tbd as _OBJC_CLASS_$_X too (checked); fall back to bare name
    # Other iOS 16 libraries that export the symbol (the rewriter can retarget the import there).
    elsewhere = {}
    import glob
    import os
    for tbd in sorted(glob.glob(os.path.join(r.IOS16_TBDS, '*.tbd'))):
        b = os.path.basename(tbd)[:-4]
        if not (b.startswith('libswift') or b in ('UIKit', 'UIKitCore', 'UIFoundation', 'QuartzCore', 'CoreText',
                                                  'CoreGraphics', 'Foundation', 'CoreFoundation', 'CoreImage',
                                                  'ImageIO', 'Symbols', 'SFSymbols', 'CoreUI', 'Accessibility',
                                                  'libobjc.A.dylib', 'CoreMaterial', 'Gestures', 'BackBoardServices')):
            continue
        elsewhere[b] = r.ios16_exports('/x/' + b + '.tbd'[:0] + '/' + b)
    missing, present = [], []
    for sym, info in rows.items():
        have = sym in exports
        if not have and sym.startswith('_OBJC_CLASS_$_') and sym[len('_OBJC_CLASS_$_'):] in exports:
            have = True
        (present if have else missing).append(sym)
    where = {}
    for sym in missing:
        key = sym[len('_OBJC_CLASS_$_'):] if sym.startswith('_OBJC_CLASS_$_') else sym
        where[sym] = ','.join(b for b, ex in elsewhere.items() if sym in ex or key in ex)
    dm = demangle(missing)
    OUT.mkdir(parents=True, exist_ok=True)
    with open(OUT / f'missing_{lib}.tsv', 'w') as f:
        for sym in sorted(missing):
            f.write('\t'.join([kind_of(sym), sym, dm.get(sym, ''), ','.join(sorted(rows[sym]['importers'])),
                               'weak' if rows[sym]['weak'] else 'strong', where[sym]]) + '\n')
    with open(OUT / f'present_{lib}.txt', 'w') as f:
        f.write('\n'.join(sorted(present)) + '\n')
    nowhere = [x for x in missing if not where[x]]
    print(lib, 'imports', len(rows), 'missing from named provider', len(missing), 'present', len(present),
          'missing everywhere on iOS 16', len(nowhere))
    from collections import Counter
    print(Counter(kind_of(s) for s in missing))


main()

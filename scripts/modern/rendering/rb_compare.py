#!/usr/bin/env python3
"""Compare iOS 27 RenderBox against iOS 16 RenderBox and the RenderBox symbols SwiftUI 27 imports.

Inputs  : dumps under build/modern/rendering/dumps/{rb27,rb16}/RenderBox (ipsw dyld extract),
          /tmp/h27/x/{SwiftUI,SwiftUICore,AttributeGraph}, iOS 16 tbds (rewrite_app.ios16_exports).
Outputs : build/modern/rendering/rb_*.txt|json
"""
import json, os, re, subprocess, sys, collections
from pathlib import Path
ROOT = str(Path(__file__).resolve().parents[3])
sys.path.insert(0, ROOT + '/scripts')
import rewrite_app as r  # noqa: E402
OUT = ROOT + '/build/modern/rendering'
D = OUT + '/dumps'
os.makedirs(OUT, exist_ok=True)

def nm_defined(path):
    s = set()
    for l in subprocess.run(['nm', '-m', '-U', path], capture_output=True, text=True).stdout.splitlines():
        m = re.match(r'\s*[0-9a-f]+ \(([^)]*)\) external (\S+)', l)
        if m:
            s.add(m.group(2))
    return s

def nm_imports(path):
    """-> {symbol: provider}"""
    d = {}
    for l in subprocess.run(['nm', '-m', '-u', path], capture_output=True, text=True).stdout.splitlines():
        m = re.search(r'external (\S+) \(from ([^)]+)\)', l)
        if m:
            d[m.group(1)] = m.group(2)
        else:
            m = re.search(r'external (\S+)', l)
            if m:
                d[m.group(1)] = '?'
    return d

rb27 = nm_defined(D + '/rb27/RenderBox')
rb16 = r.ios16_exports('/System/Library/PrivateFrameworks/RenderBox.framework/RenderBox')
print('RenderBox27 exports', len(rb27), 'RenderBox16 exports', len(rb16))

def cls(s, kind='_OBJC_CLASS_$_'):
    return {x[len(kind):] for x in s if x.startswith(kind)}
c27, c16 = cls(rb27), cls(rb16)
open(OUT + '/rb_classes_27.txt', 'w').write('\n'.join(sorted(c27)) + '\n')
open(OUT + '/rb_classes_16.txt', 'w').write('\n'.join(sorted(c16)) + '\n')
open(OUT + '/rb_classes_new_in_27.txt', 'w').write('\n'.join(sorted(c27 - c16)) + '\n')
open(OUT + '/rb_exports_new_in_27.txt', 'w').write('\n'.join(sorted(rb27 - rb16)) + '\n')
open(OUT + '/rb_exports_removed_in_27.txt', 'w').write('\n'.join(sorted(rb16 - rb27)) + '\n')
print('classes 27', len(c27), '16', len(c16), 'new', len(c27 - c16), 'removed', len(c16 - c27))

# SwiftUI-family imports from RenderBox
need = {}
for img in ('SwiftUI', 'SwiftUICore', 'AttributeGraph'):
    for sym, prov in nm_imports('/tmp/h27/x/' + img).items():
        if prov == 'RenderBox':
            need.setdefault(sym, []).append(img)
missing = {s: v for s, v in need.items() if s not in rb16}
print('SwiftUI-family imports from RenderBox', len(need), 'missing on iOS16', len(missing))
json.dump({'needed': need, 'missing': missing}, open(OUT + '/rb_swiftui_imports.json', 'w'), indent=1, sort_keys=True)
dm = subprocess.run(['xcrun', 'swift-demangle'], input='\n'.join(sorted(missing)), capture_output=True, text=True).stdout.splitlines()
with open(OUT + '/rb_swiftui_missing_68.txt', 'w') as f:
    for s, d in zip(sorted(missing), dm):
        f.write('%s\t%s\t%s\n' % (s, ','.join(missing[s]), d if d != s else ''))
# also check missing symbols exist in rb27
print('missing but also absent from rb27 exports:', [s for s in missing if s not in rb27])

# RenderBox27 imports
imp27 = nm_imports(D + '/rb27/RenderBox')
imp16 = nm_imports(D + '/rb16/RenderBox')
by = collections.defaultdict(list)
for s, p in imp27.items():
    by[p].append(s)
res = {}
for prov, syms in sorted(by.items()):
    path = {'QuartzCore': '/System/Library/Frameworks/QuartzCore.framework/QuartzCore',
            'Metal': '/System/Library/Frameworks/Metal.framework/Metal',
            'CoreGraphics': '/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics',
            'CoreImage': '/System/Library/Frameworks/CoreImage.framework/CoreImage',
            'CoreText': '/System/Library/Frameworks/CoreText.framework/CoreText',
            'IOSurface': '/System/Library/Frameworks/IOSurface.framework/IOSurface',
            'ImageIO': '/System/Library/Frameworks/ImageIO.framework/ImageIO',
            'Accelerate': '/System/Library/Frameworks/Accelerate.framework/Accelerate',
            'CoreFoundation': '/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation',
            'Foundation': '/System/Library/Frameworks/Foundation.framework/Foundation',
            'libSystem': '/usr/lib/libSystem.B.dylib', 'libc++': '/usr/lib/libc++.1.dylib',
            'libobjc': '/usr/lib/libobjc.A.dylib'}.get(prov)
    if path:
        ex = r.ios16_exports(path)
        miss = sorted(s for s in syms if s not in ex and s not in imp16)
        miss_strict = sorted(s for s in syms if s not in ex)
    else:
        miss = miss_strict = None
    res[prov] = {'total': len(syms), 'missing_vs_ios16_export_and_rb16_imports': miss, 'missing_vs_ios16_export': miss_strict, 'symbols': sorted(syms)}
    print('%-16s imports %4d  missing on iOS16: %s' % (prov, len(syms), 'n/a' if miss_strict is None else len(miss_strict)))
json.dump(res, open(OUT + '/rb27_imports.json', 'w'), indent=1)

#!/usr/bin/env python3
"""Hidden runtime dependencies that nm imports do not show: stdlib/Concurrency types and protocols that exist in the
iOS 27 runtime but not in iOS 16 and that the SwiftUI family mentions in its mangled-name sections
(__swift5_typeref/reflstr/capture/assocty/fieldmd/types...), where they are resolved at run time by
swift_getTypeByMangledName*, not by dyld.  Output: build/modern/swiftrt/hidden-types.json"""
import json, re, subprocess, sys
from pathlib import Path
ROOT = str(Path(__file__).resolve().parents[3])
sys.path.insert(0, ROOT + '/scripts')
import rewrite_app as r
B = ROOT + '/build/modern/swiftrt'
new = {}
for lib in ('libswiftCore', 'libswift_Concurrency', 'libswiftObservation', 'libswiftSynchronization'):
    have16 = r.ios16_exports(f'/usr/lib/swift/{lib}.dylib')
    ex27 = subprocess.check_output(['nm', '-gjU', f'{B}/ios27/{lib}.dylib'], text=True).split()
    for s in ex27:
        if s.endswith(('Mn', 'Mp')) and s.startswith('_$s') and s not in have16:
            new[s] = lib
print(len(new), 'type/protocol descriptors exported by iOS 27 but not iOS 16')
# names mentioned by the SwiftUI family
hits = {}
for img in ('SwiftUI', 'SwiftUICore', 'AttributeGraph'):
    data = open(f'/tmp/h27/x/{img}', 'rb').read()
    for s, lib in new.items():
        # descriptor name -> mangled type spelling used inside mangled strings: drop leading "_$s" and trailing Mn/Mp
        core = s[3:-2]
        if len(core) < 6: continue
        # strip the module marker only for stdlib 's' spelled types
        if core.encode() in data:
            hits.setdefault(s, []).append(img)
print(len(hits), 'of them are mentioned in SwiftUI/SwiftUICore/AttributeGraph data')
dem = subprocess.run(['xcrun', 'swift-demangle', '--simplified'], input='\n'.join(hits), capture_output=True, text=True).stdout.splitlines()
out = {k: {'lib': new[k], 'in': v, 'demangled': d} for (k, v), d in zip(hits.items(), dem)}
json.dump(out, open(B + '/hidden-types.json', 'w'), indent=1)
for k, v in sorted(out.items(), key=lambda x: x[1]['demangled']): print('  ', v['demangled'][:90].ljust(92), ','.join(v['in']))

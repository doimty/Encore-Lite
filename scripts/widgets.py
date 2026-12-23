#!/usr/bin/env python3
"""List the WidgetKit extensions of rewritten apps and what each one loads.

  widgets.py            (reads local/rewrite/<bundle>/decrypted)
"""
import json
import plistlib
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / 'scripts'))
import macho  # noqa: E402

PORTED = ('/SwiftUI.framework/SwiftUI', '/SwiftUICore.framework/SwiftUICore')


def imports(path):
    try:
        return macho.parse_imports(path.read_bytes())['ord_libs']
    except ValueError:
        return []   # not a thin arm64 Mach-O


def closure(app, binary):
    """Embedded frameworks reached from binary through @rpath, and which of them link SwiftUI."""
    seen, todo, swiftui = [], [binary], []
    while todo:
        for lib in imports(todo.pop()):
            if not lib.startswith('@rpath/'):
                continue
            path = app / 'Frameworks' / lib[7:]
            if path.is_file() and path not in seen:
                seen.append(path)
                todo.append(path)
                if any(l.endswith(PORTED) for l in imports(path)):
                    swiftui.append(path.name)
    return [p.name for p in seen], swiftui


def widgets():
    for work in sorted((ROOT / 'local/rewrite').iterdir()):
        for app in sorted(work.glob('decrypted/Payload/*.app')):
            for appex in sorted(app.rglob('*.appex')):
                info = plistlib.loads((appex / 'Info.plist').read_bytes())
                if info.get('NSExtension', {}).get('NSExtensionPointIdentifier') != 'com.apple.widgetkit-extension':
                    continue
                binary = appex / info['CFBundleExecutable']
                libs, swiftui = closure(app, binary)
                yield dict(bundle=work.name, app=app.name, appex=appex.name, executable=info['CFBundleExecutable'],
                           min=info.get('MinimumOSVersion'), frameworks=len(libs), swiftui=swiftui)


if __name__ == '__main__':
    found = list(widgets())
    for w in found:
        print('%-26s %-44s min=%-5s frameworks=%-3d swiftui=%s' % (w['bundle'][:26], w['appex'][:44], w['min'], w['frameworks'],
                                                                 ','.join(w['swiftui'])[:80]))
    print(len(found), 'widget extensions', file=sys.stderr)
    (ROOT / 'build/survey').mkdir(parents=True, exist_ok=True)
    (ROOT / 'build/survey/widgets.json').write_text(json.dumps(found, indent=1))

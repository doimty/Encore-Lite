#!/usr/bin/env python3
"""Build the SwiftUI 27 harness for the phone (EncoreModern stack) and optionally deploy it.

  build.py [--required-layout] [--deploy] -> build/modern/harness/out/stage/Harness.app/Harness, /usr/local/bin/encore-swiftui-harness

Compiled for Mac Catalyst against the SDK's SwiftUI, retargeted to iOS, then rewritten like a modern app:
SwiftUI/SwiftUICore go to /usr/lib/encore27 (build/modern/manifest.json) and missing names to EncoreModern16.
"""
import json
import shutil
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
sys.path.insert(0, str(ROOT / 'scripts'))
from macho import parse_imports  # noqa: E402
from apple_platform import target_platform  # noqa: E402

WORK = ROOT / 'build/modern/harness'
PHONE = ROOT / 'local/takeover/phone'


def main():
    sdk = Path(subprocess.check_output(['xcrun', '--show-sdk-path'], text=True).strip())
    ios = sdk / 'System/iOSSupport'
    if WORK.exists():
        shutil.rmtree(WORK)
    app = WORK / 'stage/Harness.app'
    app.mkdir(parents=True)
    exe = app / 'Harness'
    # With a 16 deployment target the compiler emits weak layout imports,
    # so a successful launch alone would not exercise required bindings.
    # The on-screen app is built for iOS 18, so newer views run without availability checks, as in modern apps.
    target = '18.0' if '--app' in sys.argv else '17.0' if '--required-layout' in sys.argv else '16.0'
    subprocess.run(['swiftc', '-sdk', str(sdk), '-target', f'arm64-apple-ios{target}-macabi', '-target-cpu', 'apple-a11',
                    '-O', '-F', str(ios / 'System/Library/Frameworks'), '-I', str(ios / 'usr/include'),
                    '-Xfrontend', '-disable-autolink-framework', '-Xfrontend', 'AppKit',
                    '-L', str(ios / 'usr/lib'), str(HERE / 'main.swift'), '-o', str(exe)], check=True)
    target_platform(exe, device=True)
    (app / 'Info.plist').write_text('<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict>'
                                    '<key>CFBundleIdentifier</key><string>dev.encore.harness</string>'
                                    '<key>CFBundleExecutable</key><string>Harness</string>'
                                    '<key>MinimumOSVersion</key><string>18.0</string></dict></plist>\n')
    manifest = json.loads((ROOT / 'build/modern/manifest.json').read_text())
    # The stock SDK catalog flags APIs absent on iOS 16. Exclude those
    # supplied by the selected modern framework or its Core re-export.
    catalog = WORK / 'catalog.tsv'
    providers = manifest['map']
    available = {old: set(manifest['exports'].get(new, [])) for old, new in providers.items()}
    ui = '/System/Library/Frameworks/SwiftUI.framework/SwiftUI'
    core = '/System/Library/Frameworks/SwiftUICore.framework/SwiftUICore'
    available[ui].update(available[core])
    with (ROOT / 'build/sdk/SDK16.tsv').open() as source, catalog.open('w') as output:
        for line in source:
            provider, name = line.rstrip('\n').split('\t', 1)
            if name not in available.get(provider, ()):
                output.write(line)
    cmd = [sys.executable, '-B', str(ROOT / 'scripts/rewrite_app.py'), str(WORK / 'stage'), str(WORK / 'out'),
           '--catalog', str(catalog),
           '--compat', '/usr/lib/EncoreModern16.dylib',
           '--compat-lib', str(ROOT / 'build/modern/compat/EncoreModern16.dylib'),
           '--missing', str(ROOT / 'build/modern/stage/missing.json'),
           '--forced', str(ROOT / 'shims/mobile/forced.txt'),
           '--no-sign', '--stand-in-any']
    for old, new in manifest['map'].items():
        cmd += ['--map-dylib', '%s=%s' % (old, new)]
    subprocess.run(cmd, check=True)
    out = WORK / 'out/stage/Harness.app/Harness'
    if '--required-layout' in sys.argv:
        entries = parse_imports(out.read_bytes())['entries']
        layouts = [e for e in entries if '14_layoutOptions' in e['name']]
        if len(layouts) != 4 or any(e['weak'] or e['libpath'] != providers[ui] for e in layouts):
            raise ValueError('Expected four required modern SwiftUI layout imports')
        for entry in entries:
            if entry['weak'] and entry['libpath'] == '/usr/lib/EncoreModern16.dylib':
                raise ValueError('Unexpected weak compatibility import: ' + entry['name'])
    subprocess.run(['ldid', '-S', str(out)], check=True)
    print(subprocess.check_output(['otool', '-L', str(out)], text=True))
    if '--app' in sys.argv:
        # An on-screen copy, for animations (rootful jailbreak: /Applications).
        dest = '/Applications/EncoreHarness.app'
        plist = (WORK / 'out/stage/Harness.app/Info.plist').read_text().replace(
            '</dict></plist>', '<key>CFBundleDisplayName</key><string>Harness</string>'
            '<key>UILaunchScreen</key><dict/><key>LSRequiresIPhoneOS</key><true/></dict></plist>')
        subprocess.run([str(PHONE), 'mkdir -p %s && cat > %s/Info.plist' % (dest, dest)], input=plist.encode(), check=True)
        with open(out, 'rb') as fh:
            subprocess.run([str(PHONE), 'cat > %s/Harness.new && chmod 755 %s/Harness.new && mv -f %s/Harness.new %s/Harness'
                            ' && uicache -p %s' % (dest, dest, dest, dest, dest)], stdin=fh, check=True)
        print('installed', dest)
    if '--deploy' in sys.argv:
        dest = '/usr/local/bin/encore-swiftui-harness'
        with open(out, 'rb') as fh:
            subprocess.run([str(PHONE), 'cat > %s.new && chmod 755 %s.new && mv -f %s.new %s' % (dest, dest, dest, dest)],
                           stdin=fh, check=True)
        print('deployed', dest)


if __name__ == '__main__':
    main()

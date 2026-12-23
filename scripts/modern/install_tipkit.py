#!/usr/bin/env python3
"""Retarget the TipKit backport (scripts/build_tipkit.py) onto the ported SwiftUI for EncoreModern.

  install_tipkit.py [--deploy]

Its SwiftUI imports move to /usr/lib/encore27, missing names to EncoreModern16; it installs as
/usr/lib/encore27/TipKit.framework/TipKit and is added to build/modern/manifest.json, so modern-mode rewrites
load it wherever an app asks for the system TipKit (absent on iOS 16). Run after build_modern.py (which
regenerates the manifest and calls this).
"""
import argparse
import json
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(ROOT / 'scripts'))
SYSTEM = '/System/Library/Frameworks/TipKit.framework/TipKit'
INSTALL = '/usr/lib/encore27/TipKit.framework/TipKit'
PHONE = ROOT / 'local/takeover/phone'
WORK = ROOT / 'build/modern/tipkit'
PLIST = ('<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict>'
         '<key>CFBundleIdentifier</key><string>com.apple.TipKit</string>'
         '<key>CFBundleExecutable</key><string>TipKit</string>'
         '<key>CFBundlePackageType</key><string>FMWK</string></dict></plist>\n')


def install(deploy):
    source = ROOT / 'build/tipkit/TipKit'
    if not source.is_file():
        subprocess.run([sys.executable, '-B', str(ROOT / 'scripts/build_tipkit.py')], check=True)
    if WORK.exists():
        shutil.rmtree(WORK)
    stage = WORK / 'stage/TipKit.framework'
    stage.mkdir(parents=True)
    shutil.copy(source, stage / 'TipKit')
    subprocess.run(['install_name_tool', '-id', INSTALL, str(stage / 'TipKit')], check=True,
                   capture_output=True)
    (stage / 'Info.plist').write_text(PLIST)
    manifest_path = ROOT / 'build/modern/manifest.json'
    manifest = json.loads(manifest_path.read_text())
    cmd = [sys.executable, '-B', str(ROOT / 'scripts/rewrite_app.py'), str(stage), str(WORK / 'out'),
           '--compat', '/usr/lib/EncoreModern16.dylib',
           '--compat-lib', str(ROOT / 'build/modern/compat/EncoreModern16.dylib'),
           '--missing', str(ROOT / 'build/modern/stage/missing.json'),
           '--forced', str(ROOT / 'shims/mobile/forced.txt'), '--no-sign', '--stand-in-any']
    for old, new in manifest['map'].items():
        if old != SYSTEM:
            cmd += ['--map-dylib', '%s=%s' % (old, new)]
    subprocess.run(cmd, check=True, capture_output=True)
    built = WORK / 'out/TipKit.framework/TipKit'
    subprocess.run(['codesign', '-f', '-s', '-', str(built)], check=True, capture_output=True)
    exports = subprocess.check_output(['nm', '-gjU', str(built)], text=True).split()
    manifest['map'][SYSTEM] = INSTALL
    manifest['exports'][INSTALL] = sorted(exports)
    manifest_path.write_text(json.dumps(manifest))
    print('TipKit: %d exports, manifest updated' % len(exports))
    if deploy:
        bundle = INSTALL.rsplit('/', 1)[0]
        for name, path in (('Info.plist', built.parent / 'Info.plist'), ('TipKit', built)):
            dest = '%s/%s' % (bundle, name)
            with open(path, 'rb') as fh:
                subprocess.run([str(PHONE), 'mkdir -p %s && cat > %s.new && chmod 755 %s.new && mv -f %s.new %s'
                                % (bundle, dest, dest, dest, dest)], stdin=fh, check=True)
        print('deployed', INSTALL)


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('--deploy', action='store_true')
    install(ap.parse_args().deploy)

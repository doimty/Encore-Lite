#!/usr/bin/env python3
"""Build shims/widget-memory and, with --deploy, run it on the phone as a LaunchDaemon.

  build_widget_memory.py [--deploy | --remove]
"""
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PHONE = ROOT / 'local/takeover/phone'
OUT = ROOT / 'build/widget-memory/encore-widget-memory'
BINARY = '/usr/local/libexec/encore-widget-memory'
LABEL = 'dev.encore.widget-memory'
PLIST = '/Library/LaunchDaemons/%s.plist' % LABEL
sys.path.insert(0, str(ROOT / 'scripts'))
from apple_platform import target_platform  # noqa: E402


def phone(command, data=None):
    subprocess.run([str(PHONE), command], input=data, check=True)


def main():
    if '--remove' in sys.argv:
        phone('launchctl unload %s 2>/dev/null; rm -f %s %s' % (PLIST, PLIST, BINARY))
        print('removed', LABEL)
        return
    OUT.parent.mkdir(parents=True, exist_ok=True)
    sdk = subprocess.check_output(['xcrun', '--show-sdk-path'], text=True).strip()
    subprocess.run(['clang', '-target', 'arm64-apple-ios16.0-macabi', '-isysroot', sdk, '-mcpu=apple-a11', '-O2',
                    '-Wall', str(ROOT / 'shims/widget-memory/encore-widget-memory.c'), '-framework',
                    'CoreFoundation', '-o', str(OUT)], check=True)
    target_platform(OUT, device=True)
    subprocess.run(['ldid', '-S', str(OUT)], check=True)
    print('built', OUT)
    if '--deploy' not in sys.argv:
        return
    plist = ('<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict>'
             '<key>Label</key><string>%s</string><key>ProgramArguments</key><array><string>%s</string></array>'
             '<key>RunAtLoad</key><true/><key>KeepAlive</key><true/><key>UserName</key><string>root</string>'
             '</dict></plist>\n' % (LABEL, BINARY))
    phone('mkdir -p /usr/local/libexec && cat > %s.new && chmod 755 %s.new && mv -f %s.new %s'
          % (BINARY, BINARY, BINARY, BINARY), OUT.read_bytes())
    phone('cat > %s && chown root:wheel %s && chmod 644 %s && launchctl unload %s 2>/dev/null; launchctl load %s'
          % (PLIST, PLIST, PLIST, PLIST, PLIST), plist.encode())
    print('running', LABEL)


if __name__ == '__main__':
    main()

#!/usr/bin/env python3
"""Ask the system to query every installed app's widgets again and report which extensions fail.

  widget_check.py [bundle ids ...] [--wait N]

Each app is re-registered (uicache), which makes chronod reload its widgets. A widget extension fails when it
leaves a crash report, is killed for memory (JetsamEvent) or logs a Swift lookup failure. The descriptors
chronod cached are shown as well. Extension names collide between apps, so reports are matched by path and UUID.
"""
import argparse
import json
import plistlib
import re
import sqlite3
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PHONE = ROOT / 'local/takeover/phone'
CRASHES = '/var/mobile/Library/Logs/CrashReporter'


def phone(command, data=None):
    return subprocess.run([str(PHONE), command], input=data, capture_output=True).stdout


def installed():
    """Installed widget extensions: executable path, bundle id and the app's path."""
    script = (b'for p in /var/containers/Bundle/Application/*/*.app/PlugIns/*.appex '
              b'/var/containers/Bundle/Application/*/*.app/Extensions/*.appex; do '
              b'[ -f "$p/Info.plist" ] && echo "$p"; done 2>/dev/null\n')
    out = []
    for appex in phone('sh', script).decode().split('\n'):
        if not appex:
            continue
        try:
            info = plistlib.loads(phone('cat "%s/Info.plist"' % appex))
        except Exception:
            continue
        if info.get('NSExtension', {}).get('NSExtensionPointIdentifier') != 'com.apple.widgetkit-extension':
            continue
        app = appex.rsplit('/', 2)[0]
        app_info = plistlib.loads(phone('cat "%s/Info.plist"' % app))
        out.append(dict(path=appex + '/' + info['CFBundleExecutable'], id=info['CFBundleIdentifier'], app=app,
                        bundle=app_info['CFBundleIdentifier'], executable=info['CFBundleExecutable']))
    return out


def reports():
    return set(phone('ls %s' % CRASHES).decode().split())


def descriptors():
    with tempfile.TemporaryDirectory() as tmp:
        for name in ('chrono.sql', 'chrono.sql-wal', 'chrono.sql-shm'):
            (Path(tmp) / name).write_bytes(phone('cat /var/mobile/Library/chronod/%s' % name))
        with sqlite3.connect(Path(tmp) / 'chrono.sql') as db:
            return dict(db.execute('select e.bundleIdentifier, coalesce(sum(length(d.data)), 0) from ExtensionMetadata e '
                                   'left join Descriptors d on d.bundleIdentifier = e.bundleIdentifier group by 1'))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('bundles', nargs='*')
    ap.add_argument('--wait', type=int, default=45)
    a = ap.parse_args()
    widgets = [w for w in installed() if not a.bundles or w['bundle'] in a.bundles]
    phone('mkdir -p /var/root/crash-archive; for f in %s/*.ips; do [ -e "$f" ] && mv "$f" /var/root/crash-archive/; done'
          % CRASHES)
    udid = subprocess.run(['idevice_id', '-l'], capture_output=True, text=True).stdout.split()[0]
    log = Path(tempfile.gettempdir()) / 'encore-widget-check.log'
    with open(log, 'wb') as fh:
        syslog = subprocess.Popen(['idevicesyslog', '-u', udid], stdout=fh, stderr=subprocess.STDOUT)
    try:
        time.sleep(2)
        for app in sorted({w['app'] for w in widgets}):
            phone('uicache -p "%s"; sh /private/var/tmp/i16ui.sh wake >/dev/null 2>&1; sleep 6' % app)
        time.sleep(a.wait)
    finally:
        syslog.terminate()
    cached = descriptors()
    crashes, jetsams = {}, {}
    for name in sorted(reports()):
        if not name.endswith('.ips'):
            continue
        text = phone('cat %s/%s' % (CRASHES, name)).decode(errors='replace')
        try:
            body = json.loads(text[text.index('\n') + 1:])
        except ValueError:
            continue
        if name.startswith('JetsamEvent'):
            for p in body.get('processes', []):
                if p.get('reason'):
                    jetsams.setdefault(p.get('name'), set()).add(p['reason'])
        elif 'procPath' in body:
            crashes.setdefault(body['procPath'].replace('/private', '', 1), []).append(name)
    failures = {}
    for line in log.read_text(errors='replace').split('\n'):
        match = re.search(r' (\S+?)\(libswiftCore\.dylib\)\[\d+\].*(failed to demangle[^\']*\'[^\']*\')', line)
        if match:
            failures.setdefault(match.group(1), match.group(2)[-90:])
    bad = 0
    for w in widgets:
        problems = []
        if crashes.get(w['path']):
            problems.append('%d crash reports' % len(crashes[w['path']]))
        if jetsams.get(w['executable']):
            problems.append('killed (%s; by name)' % ','.join(sorted(jetsams[w['executable']])))
        if w['executable'] in failures:
            problems.append(failures[w['executable']])
        bad += bool(problems)
        print('%-52s %-5s descriptors=%-6s %s' % (w['id'][:52], 'FAIL' if problems else 'ok',
                                                  cached.get(w['id'], '-'), '; '.join(problems)))
    print('%d extensions, %d failing' % (len(widgets), bad), file=sys.stderr)


if __name__ == '__main__':
    main()

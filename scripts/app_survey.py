#!/usr/bin/env python3
"""Survey third-party apps on the phone: identity, rewrite state, and (with --launch) whether each one starts.

  app_survey.py                     table of installed App Store apps
  app_survey.py --launch [names]    also launch each, wait, record alive/crash and a screenshot
  app_survey.py --launch --background 20   then send each to the Home Screen and check it again
"""
import argparse
import json
import plistlib
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TAKEOVER = ROOT / 'local/takeover'
PHONE = TAKEOVER / 'phone'
OUT = ROOT / 'build/survey'
CRASHES = '/var/mobile/Library/Logs/CrashReporter'


def phone(cmd, binary=False, check=False, timeout=120):
    r = subprocess.run([str(PHONE), cmd], capture_output=True, timeout=timeout)
    if check and r.returncode:
        raise RuntimeError(r.stderr.decode(errors='replace'))
    return r.stdout if binary else r.stdout.decode(errors='replace')


def apps():
    found = []
    for path in phone('ls -d /var/containers/Bundle/Application/*/*.app').splitlines():
        raw = phone('cat "%s/Info.plist"' % path, binary=True)
        try:
            info = plistlib.loads(raw)
        except Exception:
            continue
        bid = info.get('CFBundleIdentifier', '')
        if not bid or bid.startswith('com.apple.') and bid != 'com.apple.TestFlight':
            continue
        exe = info.get('CFBundleExecutable', '')
        # Load commands are near the start of the file: the compat library path and the encryption flag.
        head = phone('head -c 262144 "%s/%s"' % (path, exe), binary=True)
        state = 'modern' if b'/usr/lib/EncoreModern16.dylib' in head else \
                'compat' if b'/usr/lib/EncoreApps16.dylib' in head else 'original'
        found.append(dict(name=Path(path).stem, path=path, bundle=bid, exe=exe,
                          version=info.get('CFBundleShortVersionString', ''),
                          minos=info.get('MinimumOSVersion', ''), state=state, encrypted=encrypted(head)))
    return sorted(found, key=lambda a: a['name'].lower())


def encrypted(head):
    import struct
    if len(head) < 32 or head[:4] != b'\xcf\xfa\xed\xfe':
        return None
    ncmds = struct.unpack_from('<I', head, 16)[0]
    off = 32
    for _ in range(ncmds):
        if off + 8 > len(head):
            break
        cmd, size = struct.unpack_from('<II', head, off)
        if cmd == 0x2c:
            return bool(struct.unpack_from('<I', head, off + 16)[0])
        off += size
    return False


def crash_names(exe):
    return set(n for n in phone('ls %s' % CRASHES).splitlines() if n.startswith(exe + '-'))


def running(app):
    return bool(phone('ps -A -o comm | grep -F "/%s.app/%s" | head -1' % (app['name'], app['exe'])).strip())


def launch(app, wait, background=0):
    before = crash_names(app['exe'])
    # -9: a suspended app only receives SIGTERM when it is resumed, so it would die as this launch wakes it.
    phone('sh /private/var/tmp/i16ui.sh wake; sleep 1; killall -9 "%s" 2>/dev/null; sleep 1; uiopen --bundleid %s'
          % (app['exe'], app['bundle']))
    time.sleep(wait)
    alive = running(app)
    OUT.mkdir(parents=True, exist_ok=True)
    shot = OUT / (app['name'].replace(' ', '_') + '.png')
    subprocess.run([str(TAKEOVER / 'shot'), 'survey'], cwd=TAKEOVER, capture_output=True)
    if (TAKEOVER / 'survey.png').exists():
        (TAKEOVER / 'survey.png').replace(shot)
    survived = None
    if background:
        phone('sh /private/var/tmp/i16ui.sh swipe 188 808 188 300 300')
        time.sleep(background)
        survived = running(app)
    new = sorted(crash_names(app['exe']) - before)
    phone('killall -9 "%s" 2>/dev/null' % app['exe'])
    return dict(alive=alive, survived_background=survived, crashes=new, shot=str(shot))


def crash_summary(name):
    raw = phone("cat '%s/%s'" % (CRASHES, name))
    try:
        d = json.loads(raw.partition('\n')[2])
        th = d['threads'][d['faultingThread']]
        imgs = d['usedImages']
        frames = ['%s:%s' % (imgs[f['imageIndex']].get('name') or '?', f.get('symbol') or hex(f['imageOffset']))
                  for f in (d.get('lastExceptionBacktrace') or th['frames'])[:8]]
        why = d.get('exception', {}).get('type', '') + ' ' + d.get('termination', {}).get('indicator', '')
        details = d.get('termination', {}).get('details') or d.get('termination', {}).get('reasons') or ''
        return why, str(details)[:600], frames
    except Exception as e:
        return 'unparsed', str(e), []


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--launch', action='store_true')
    ap.add_argument('--wait', type=int, default=20)
    ap.add_argument('--background', type=int, default=0)
    ap.add_argument('names', nargs='*')
    a = ap.parse_args()
    found = apps()
    if a.names:
        found = [x for x in found if x['name'] in a.names or x['bundle'] in a.names]
    for x in found:
        print('%-20s %-40s %-10s min=%-6s %-8s %s' % (x['name'], x['bundle'], x['version'], x['minos'], x['state'],
                                                     'ENCRYPTED' if x['encrypted'] else ''), flush=True)
        if a.launch:
            r = launch(x, a.wait, a.background)
            x.update(r)
            print('    alive=%s background=%s crashes=%s' % (r['alive'], r['survived_background'], r['crashes']), flush=True)
            for c in r['crashes'][-1:]:
                why, details, frames = crash_summary(c)
                print('    ', why, details)
                for f in frames:
                    print('        ', f[:150])
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / 'survey.json').write_text(json.dumps(found, indent=1))


if __name__ == '__main__':
    main()

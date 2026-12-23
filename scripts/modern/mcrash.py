#!/usr/bin/env python3
"""Summarize the newest crash report of a process, symbolicating frames inside EncoreModern
libraries (/usr/lib/encore27/*) against the iOS 27 dyld cache.

  mcrash.py <process name> [--frames N]
"""
import argparse
import json
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
sys.path.insert(0, str(HERE / 'relink27'))
import dsc  # noqa: E402

PHONE = ROOT / 'local/takeover/phone'
sys.path.insert(0, str(HERE))
from build_modern import IMAGES  # noqa: E402

# image name in a crash report (SwiftUI or SwiftUI.dylib) -> install path in the iOS 27 cache
ORIG = {}
for _name, _orig in IMAGES:
    ORIG[_name] = ORIG[_name + '.dylib'] = _orig


def phone(cmd):
    return subprocess.run([str(PHONE), cmd], capture_output=True).stdout


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('process')
    ap.add_argument('--frames', type=int, default=24)
    a = ap.parse_args()
    name = phone("ls -t /var/mobile/Library/Logs/CrashReporter/ | grep '^%s-' | head -1" % a.process).decode().strip()
    if not name:
        sys.exit('no crash report')
    raw = phone('cat /var/mobile/Library/Logs/CrashReporter/%s' % name).decode(errors='replace')
    head, _, body = raw.partition('\n')
    d = json.loads(body)
    print(name, d.get('exception', {}).get('type'), d.get('exception', {}).get('signal'),
          d.get('exception', {}).get('subtype', ''))
    if d.get('asi'):
        print('asi:', json.dumps(d['asi'])[:600])
    imgs = d['usedImages']
    cache = None
    rev = {}

    def sym(img_name, off):
        nonlocal cache
        if img_name not in ORIG:
            return ''
        if cache is None:
            cache = dsc.Cache(dsc.IOS27)
        im = cache.by_path[ORIG[img_name]].parse()
        addr = im.text()['vm'] + off
        r = subprocess.run(['ipsw', 'dyld', 'a2s', dsc.IOS27, hex(addr)], capture_output=True, text=True)
        line = (r.stdout.strip().splitlines() or [''])[-1]
        return line.split(': ', 1)[-1][:160]

    def show(frames, title):
        print(title)
        for i, f in enumerate(frames[:a.frames]):
            im = imgs[f['imageIndex']]
            n = im.get('name') or '?'
            s = f.get('symbol') or sym(n, f['imageOffset'])
            print('  %2d %-28s %#9x %s' % (i, n, f['imageOffset'], s))

    th = d['threads'][d['faultingThread']]
    show(th['frames'], 'faulting thread:')
    if d.get('lastExceptionBacktrace'):
        show(d['lastExceptionBacktrace'], 'exception backtrace:')


if __name__ == '__main__':
    main()

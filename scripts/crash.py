#!/usr/bin/env python3
"""Print the faulting backtrace, exception and register-to-image map of the newest crash of a process.

  crash.py <name prefix> [--frames N] [--threads]
"""
import argparse
import json
import subprocess
from pathlib import Path

PHONE = Path(__file__).resolve().parent.parent / 'local/takeover/phone'
DIR = '/var/mobile/Library/Logs/CrashReporter'


def phone(cmd):
    return subprocess.run([str(PHONE), cmd], capture_output=True).stdout.decode(errors='replace')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('name')
    ap.add_argument('--frames', type=int, default=20)
    ap.add_argument('--regs', action='store_true')
    a = ap.parse_args()
    report = phone("ls -t %s | grep -- '^%s-' | head -1" % (DIR, a.name)).strip()
    if not report:
        raise SystemExit('no crash report')
    d = json.loads(phone("cat '%s/%s'" % (DIR, report)).partition('\n')[2])
    imgs = d['usedImages']

    def where(v):
        for im in imgs:
            if im['base'] <= v < im['base'] + im.get('size', 0):
                return '%s+%#x' % ((im.get('path') or '?').split('/')[-1], v - im['base'])
        return hex(v)

    print(report, d.get('exception', {}).get('type'), d.get('exception', {}).get('subtype', ''))
    term = d.get('termination', {})
    for k in ('indicator', 'details', 'reasons'):
        if term.get(k):
            print(' ', k, str(term[k])[:900])
    if d.get('asi'):
        print('  asi', json.dumps(d['asi'])[:600])
    th = d['threads'][d['faultingThread']]
    for title, frames in (('thread', th['frames']), ('exception', d.get('lastExceptionBacktrace') or [])):
        if frames:
            print('%s:' % title)
        for i, f in enumerate(frames[:a.frames]):
            im = imgs[f['imageIndex']]
            print('  %2d %-30s %#9x %s' % (i, im.get('name') or '?', f['imageOffset'], (f.get('symbol') or '')[:110]))
    if a.regs:
        st = th['threadState']
        print({'x%d' % i: where(x['value']) for i, x in enumerate(st['x'])})
        print('lr', where(st['lr']['value']), 'pc', where(st['pc']['value']))


if __name__ == '__main__':
    main()

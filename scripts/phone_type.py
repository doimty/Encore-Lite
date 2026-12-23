#!/usr/bin/env python3
"""Type on the iPhone X's on-screen keyboard (375x812 points) by tapping keys with hidtap.

  phone_type.py <text> [--dot X]     lowercase letters, space and '.'; --dot is the x of the '.' key, which
                                     moves with the keyboard type (check a screenshot first)
"""
import argparse
import subprocess
from pathlib import Path

PHONE = Path(__file__).resolve().parent.parent / 'local/takeover/phone'
ROWS = (('qwertyuiop', 19, 549), ('asdfghjkl', 37, 603), ('zxcvbnm', 75, 657))
STEP = 37.5


def positions(dot_x):
    keys = {c: (x0 + STEP * i, y) for letters, x0, y in ROWS for i, c in enumerate(letters)}
    keys[' '] = (150, 712)
    keys['.'] = (dot_x, 712)
    return keys


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('text')
    ap.add_argument('--dot', type=float, default=257)
    a = ap.parse_args()
    keys = positions(a.dot)
    taps = '; '.join('sh /private/var/tmp/i16ui.sh tap %d %d >/dev/null 2>&1' % keys[c] for c in a.text)
    subprocess.run([str(PHONE), taps], check=True)


if __name__ == '__main__':
    main()

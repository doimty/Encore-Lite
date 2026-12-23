#!/usr/bin/env python3
"""Selectors the ported SwiftUI images send that no class implements on the phone.

  selector_gaps.py [--images SwiftUI SwiftUICore ...]   (writes build/modern/selector-gaps.txt)

Gathers selector references from the iOS 27 cache images, then asks encore-modern-load on the phone which of
them nothing responds to (after loading UIKit and the ported images). Private names (leading _) sent to UIKit
objects are the usual crash: -[UIImage _hasImageAsset] and friends.
"""
import argparse
import json
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE / 'relink27'))
import build_modern  # noqa: E402
import dsc  # noqa: E402
import relink27  # noqa: E402

PHONE = ROOT / 'local/takeover/phone'


def selectors(cache, path):
    R = relink27.Relinker(cache, path, '/x', {}, set()).run()
    found = {s if isinstance(s, str) else s.decode() for s in R.sel_slot}
    refs = R.im.section('__DATA_CONST', '__objc_selrefs')
    if refs:
        _, targets, _, _ = cache.pointers(refs.addr, refs.addr + refs.size)
        found |= {cache.cstr(int(t)).decode() for t in targets}
    return found


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--images', nargs='*', default=['SwiftUI', 'SwiftUICore'])
    a = ap.parse_args()
    cache = dsc.Cache(dsc.IOS27)
    paths = dict(build_modern.IMAGES)
    used = {}
    for name in a.images:
        for s in selectors(cache, paths[name]):
            used.setdefault(s, set()).add(name)
    listing = ''.join(s + '\n' for s in sorted(used))
    subprocess.run([str(PHONE), 'cat > /private/var/tmp/selectors.txt'], input=listing.encode(), check=True)
    load = ['/usr/lib/EncoreModern16.dylib', '/System/Library/Frameworks/UIKit.framework/UIKit']
    load += [build_modern.install_path(n, paths[n]) for n in a.images]
    out = subprocess.run([str(PHONE), '/usr/local/bin/encore-modern-load %s nosel:/private/var/tmp/selectors.txt 2>/dev/null'
                          % ' '.join(load)], capture_output=True, text=True).stdout
    gaps = [l[6:] for l in out.splitlines() if l.startswith('nosel ')]
    report = ''.join('%s\t%s\n' % (s, ','.join(sorted(used.get(s, ())))) for s in gaps)
    (ROOT / 'build/modern/selector-gaps.txt').write_text(report)
    print('%d selectors sent, %d implemented by no class (%d private)'
          % (len(used), len(gaps), sum(1 for s in gaps if s.startswith('_'))))


if __name__ == '__main__':
    main()

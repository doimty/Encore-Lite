#!/usr/bin/env python3
"""Compare what encore-patch does on the phone (own probe, exports read from its shared cache) with the Mac's result.

  parity_device.py [--work FOLDER] [bundle id ...]

The two are not byte-identical everywhere, because the phone knows more than the Mac's symbol stubs. A difference counts as
equivalent only when the phone binds the name to a system library in which dlsym finds it, and the Mac bound it to that same
library weakly, or to a re-export of it in EncoreApps16 rather than to an implementation there.

Uploads the decrypted binaries kept from the Mac flow, runs probe and rewrite on the phone and compares hashes with the host
build, which parity_macho.py compares with rewrite_app.py. Leaves nothing on the phone. Installed apps are not touched.
"""
import argparse
import hashlib
import os
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'scripts'))
sys.path.insert(0, str(ROOT / 'tweak/tests'))
import macho  # noqa: E402
import rewrite_app as ra  # noqa: E402
from parity_macho import APPS, COMPAT_LIB, DATA, TOOL, findings  # noqa: E402

PHONE = str(ROOT / 'local/takeover/phone')
DIR = '/private/var/tmp/encore-parity-%d' % os.getpid()


def phone(command, **more):
    r = subprocess.run([PHONE, command], capture_output=True, **more)
    if r.returncode:
        raise SystemExit('phone: %s\n%s' % (command[:200], r.stderr.decode(errors='replace')[-1500:]))
    return r.stdout


def push(paths, folder, base):
    tar = subprocess.run(['tar', '--no-xattrs', '--no-mac-metadata', '-cf', '-', '-C', str(base), *paths], capture_output=True, check=True).stdout
    phone("mkdir -p '%s' && tar -xf - -C '%s'" % (folder, folder), input=tar)


def imports(data):
    return {e['name']: (e['libpath'], e['weak']) for e in macho.parse_imports(data)['entries']}


def differences(mac, device):
    """Imports bound differently: (those that need checking on the phone, those that are plainly different)."""
    check, wrong = set(), []
    for name in mac.keys() | device.keys():
        m, d = mac.get(name), device.get(name)
        if m == d:
            continue
        if m and d and not d[1] and d[0] != COMPAT and (m == (d[0], 1) or m[0] == COMPAT and name not in OWN):
            check.add((d[0], name))
        else:
            wrong.append('%s: Mac %s, phone %s' % (name, m, d))
    return check, wrong


COMPAT = '/usr/lib/EncoreApps16.dylib'
OWN = ra.load_exports(COMPAT_LIB)        # its own symbols, without re-exports


def check(bundle, root):
    work = Path(root) / bundle
    app = next((work / 'decrypted/Payload').glob('*.app'))
    names = [str(Path(p).relative_to(app)) for p in ra.macho_files(app)]
    names += [str(p.relative_to(app)) for p in app.rglob('*') if p.is_file() and (p.suffix == '.metallib' or p.name == 'Info.plist' and p.parent.suffix in ('.app', '.appex'))]
    phone('rm -rf %s/app %s/out' % (DIR, DIR))
    push(names, DIR + '/app', app)
    phone('cd %s && ./encore-patch probe app > found.tsv && ./encore-patch rewrite app out data EncoreApps16.dylib --findings found.tsv > log.txt 2>&1' % DIR)
    device = {}
    for line in phone("cd %s/out && find . -type f -exec sha256sum {} +" % DIR).decode().splitlines():
        device[line[66:].removeprefix('./')] = line[:64]
    probed = {tuple(l.split('\t')) for l in phone('cat %s/found.tsv' % DIR).decode().splitlines()}
    with tempfile.TemporaryDirectory(prefix='encore-parity') as d:
        d = Path(d)
        (d / 'f.tsv').write_text(findings(work)[3])
        subprocess.run([TOOL, 'rewrite', app, d / 'out', DATA, COMPAT_LIB, '--tbds', ra.IOS16_TBDS, '--findings', d / 'f.tsv'], check=True, capture_output=True)
        host = {str(p.relative_to(d / 'out')): p for p in (d / 'out').rglob('*') if p.is_file()}
        bad = ['%s: only on the %s' % (n, 'phone' if n in device else 'Mac') for n in sorted(set(host) ^ set(device))]
        same, equivalent, checks = 0, 0, {}
        for n in sorted(set(host) & set(device)):
            mine = host[n].read_bytes()
            if hashlib.sha256(mine).hexdigest() == device[n]:
                same += 1
                continue
            other = phone("cat '%s/out/%s'" % (DIR, n))
            if n.endswith('.metallib'):
                bad.append(n + ': shaders differ')
                continue
            checks[n], wrong = differences(imports(mine), imports(other))
            if wrong:
                bad.append('%s: %d real differences, e.g. %s' % (n, len(wrong), wrong[:3]))
        lines = ''.join('%s\t%s\n' % c for c in sorted(set().union(*checks.values())))
        absent = {tuple(l.split('\t')) for l in phone('/usr/local/bin/encore-symbol-check || true', input=lines.encode()).decode().splitlines()}
        for n, wanted in checks.items():
            if wanted & absent:
                bad.append('%s: bound to symbols the phone lacks: %s' % (n, sorted(wanted & absent)[:3]))
            elif not any(b.startswith(n + ':') for b in bad):
                equivalent += 1
    print('%-32s %3d identical, %d equivalent (%d names checked), %d different; %d probe findings'
          % (bundle, same, equivalent, lines.count('\n'), len(bad), len(probed)), flush=True)
    for line in bad[:5]:
        print('    ' + line[:900])
    return len(bad)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--work', default=str(ROOT / 'local/rewrite'))
    ap.add_argument('apps', nargs='*')
    a = ap.parse_args()
    phone('rm -rf %s; mkdir -p %s' % (DIR, DIR))
    push(['encore-patch'], DIR, ROOT / 'build/tweak/device')
    push(['data'], DIR, ROOT / 'build/tweak')
    push([COMPAT_LIB.name], DIR, COMPAT_LIB.parent)
    try:
        failed = sum(check(b, a.work) for b in a.apps or APPS)
    finally:
        phone('rm -rf ' + DIR)
    return 1 if failed else 0


if __name__ == '__main__':
    sys.exit(main())

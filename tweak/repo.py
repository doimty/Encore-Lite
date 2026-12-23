#!/usr/bin/env python3
"""Build the package repository for Sileo: build/tweak/repo, ready to copy to a web server.

  repo.py [package.deb ...]     default: every package in build/tweak

ElleKit and AppSync Unified, which Encore Lite depends on, are added as their authors published them: ElleKit with its license
(BSD), AppSync Unified with its source (GPLv3).

Copy it with the package first and Release last, so that a phone reading it meanwhile sees matching files.
"""
import bz2
import gzip
import hashlib
import io
import shutil
import sys
import tarfile
import urllib.request
from email.utils import formatdate
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / 'build/tweak/repo'
URL = 'https://repo.px86.dev'
# Sileo refuses a source that does not name the phone's own architecture, even if it has nothing for it.
ARCHITECTURES = 'iphoneos-arm iphoneos-arm64 iphoneos-arm64e'
APPSYNC = 'https://github.com/akemin-dayo/AppSync'
APPSYNC_COMMIT = '235aca6cddfbdc9fa87fcb5b2aec2df37ed6d65a'
ELLEKIT = 'https://github.com/tealbathingsuit/ellekit'
OFFICIAL = {        # published name: (address, SHA-256)
    'debs/ellekit_1.2_iphoneos-arm.deb': (
        'https://ellekit.space/pool/ellekit_1.2_iphoneos-arm.deb', '3ae1e48245c947fb4f6011a89ecf9d19c89832dda76c5af0350c95d2f123ef93'),
    'debs/ellekit_1.2_iphoneos-arm64.deb': (
        'https://ellekit.space/pool/ellekit_1.2_iphoneos-arm64.deb', 'e21dc91bdc1be193dc915daecfff45256239b4fe583a36861e662ab1f43906dc'),
    'source/ellekit-LICENSE.txt': (
        'https://raw.githubusercontent.com/tealbathingsuit/ellekit/24033cc3cfa78cfd64908fc9f4b63f1880adeb93/LICENSE',
        'ac3842df55783a43c093806730c480cecdd3c011dfb7fd001ec1ed5258fb0c08'),
    'debs/ai.akemi.appsyncunified_116.0_iphoneos-arm.deb': (
        '%s/releases/download/116.0/ai.akemi.appsyncunified_116.0_iphoneos-arm.akemi-git-%s.deb' % (APPSYNC, APPSYNC_COMMIT),
        '0036f28fcbdb165d4f58968a237ca9fe7b6ed33fea25b9a5eb1fc141f6bf5a09'),
    'debs/ai.akemi.appsyncunified_116.0_iphoneos-arm64.deb': (
        '%s/releases/download/116.0/ai.akemi.appsyncunified_116.0_iphoneos-arm64.akemi-git-%s.deb' % (APPSYNC, APPSYNC_COMMIT),
        '2bdaac72a6d1b006309b7dd28f51b1e3d351d3d8758fc9f08ca670f1d71eb382'),
    'source/AppSync-116.0.tar.gz': (
        '%s/archive/%s.tar.gz' % (APPSYNC, APPSYNC_COMMIT), 'f816f6e63dc2f8852855f4bce3e047487a2876f92484ae1fc90caf9dd6eea1e7'),
}
PAGE = '''<!doctype html>
<html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>px86 repo</title>
<style>:root{color-scheme:light dark}body{font:17px/1.5 -apple-system,system-ui,sans-serif;max-width:32rem;margin:12vh auto;padding:0 16px}
a.add{display:inline-block;padding:10px 20px;border-radius:12px;background:#0a6cff;color:#fff;text-decoration:none;font-weight:600}
code{font-size:15px}li{margin:6px 0}</style>
<h1>px86 repo</h1>
<p><a class="add" href="sileo://source/%s">Add to Sileo</a></p>
<p>Or add <code>%s</code> as a source by hand.</p>
<h2>Encore Lite %s</h2>
<p>Runs App Store apps that need iOS 17 or 18 on iOS 16.</p>
<ul><li>For iOS 16 on an A11 or older, on a rootful or rootless jailbreak. Rootless support is new and has been tested
on one phone.</li>
<li>Sileo also installs ElleKit and AppSync Unified, which it needs.</li>
<li>After installing it, get apps from the App Store as usual. Each one is adapted on the phone, which takes about a minute.</li>
<li>Not every app works.</li></ul>
<h2>ElleKit</h2>
<p>By Évelyne Bélanger, under the BSD 3-Clause license. This is the official release, unmodified:
<a href="%s">project</a>, <a href="source/ellekit-LICENSE.txt">license</a>.</p>
<h2>AppSync Unified</h2>
<p>By Karen/あけみ and Linus Yang, licensed under GPLv3. This is the official release, unmodified:
<a href="%s">project</a>, <a href="source/AppSync-116.0.tar.gz">source code</a>.</p></html>
'''


def control(deb):
    data, at = deb.read_bytes(), 8
    while at < len(data):
        name, size = data[at:at + 16].decode().strip().rstrip('/'), int(data[at + 48:at + 58])
        if name.startswith('control.tar'):
            with tarfile.open(fileobj=io.BytesIO(data[at + 60:at + 60 + size])) as tar:
                return next(tar.extractfile(m) for m in tar if m.name.lstrip('./') == 'control').read().decode()
        at += 60 + size + size % 2
    raise ValueError('no control file in %s' % deb)


def official():
    """Put the third-party files in place, downloading each once."""
    cache = ROOT / 'build/tweak/official'
    for name, (url, digest) in OFFICIAL.items():
        kept, out = cache / Path(name).name, OUT / name
        if not kept.exists():
            cache.mkdir(parents=True, exist_ok=True)
            with urllib.request.urlopen(url, timeout=60) as response:
                kept.write_bytes(response.read())
        if hashlib.sha256(kept.read_bytes()).hexdigest() != digest:
            raise SystemExit('%s is not the expected file; delete it to download it again' % kept)
        out.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(kept, out)


def main():
    debs = [Path(p) for p in sys.argv[1:]] or sorted((ROOT / 'build/tweak').glob('*.deb'))
    shutil.rmtree(OUT, ignore_errors=True)
    (OUT / 'debs').mkdir(parents=True)
    for deb in debs:
        shutil.copy(deb, OUT / 'debs' / deb.name)
    official()
    entries, version = [], ''
    for deb in sorted((OUT / 'debs').iterdir()):
        data, text = deb.read_bytes(), control(deb).rstrip('\n')
        if text.startswith('Package: dev.px86.encore-lite\n'):
            version = next(line[9:] for line in text.splitlines() if line.startswith('Version: '))
        entries.append('%s\nFilename: debs/%s\nSize: %d\nMD5sum: %s\nSHA256: %s\n'
                       % (text, deb.name, len(data), hashlib.md5(data).hexdigest(), hashlib.sha256(data).hexdigest()))
    packages = '\n'.join(entries).encode()
    files = {'Packages': packages, 'Packages.gz': gzip.compress(packages, mtime=0), 'Packages.bz2': bz2.compress(packages)}
    release = 'Origin: px86\nLabel: px86\nSuite: stable\nCodename: ios\nArchitectures: %s\nComponents: main\n' \
              'Description: px86 repo\nDate: %s\n' % (ARCHITECTURES, formatdate(usegmt=True))
    for title, kind in (('MD5Sum', 'md5'), ('SHA256', 'sha256')):
        release += '%s:\n' % title + ''.join(' %s %d %s\n' % (hashlib.new(kind, d).hexdigest(), len(d), n) for n, d in files.items())
    files.update(Release=release.encode(), **{'index.html': (PAGE % (URL, URL, version, ELLEKIT, APPSYNC)).encode()})
    for name, data in files.items():
        (OUT / name).write_bytes(data)
    print('%s: %d packages' % (OUT, len(entries)))


if __name__ == '__main__':
    main()

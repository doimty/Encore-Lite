#!/usr/bin/env python3
"""Build the package repository for Sileo: build/tweak/repo, ready to copy to a web server.

  repo.py [package.deb ...]     default: every package in build/tweak

Copy it with the package first and Release last, so that a phone reading it meanwhile sees matching files.
"""
import bz2
import gzip
import hashlib
import io
import lzma
import shutil
import sys
import tarfile
from email.utils import formatdate
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / 'build/tweak/repo'
URL = 'https://repo.px86.dev'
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
<ul><li>For iOS 16 with a rootful palera1n jailbreak and ElleKit.</li>
<li>Needs AppSync Unified, from <code>https://cydia.akemi.ai</code>.</li>
<li>After installing it, get apps from the App Store as usual. Each one is adapted on the phone, which takes about a minute.</li>
<li>Not every app works.</li></ul></html>
'''


def control(deb):
    data, at = deb.read_bytes(), 8
    while at < len(data):
        name, size = data[at:at + 16].decode().strip().rstrip('/'), int(data[at + 48:at + 58])
        if name.startswith('control.tar'):
            with tarfile.open(fileobj=io.BytesIO(lzma.decompress(data[at + 60:at + 60 + size]))) as tar:
                return tar.extractfile('./control').read().decode()
        at += 60 + size + size % 2
    raise ValueError('no control file in %s' % deb)


def main():
    debs = [Path(p) for p in sys.argv[1:]] or sorted((ROOT / 'build/tweak').glob('*.deb'))
    shutil.rmtree(OUT, ignore_errors=True)
    (OUT / 'debs').mkdir(parents=True)
    entries, version = [], ''
    for deb in debs:
        data, text = deb.read_bytes(), control(deb).rstrip('\n')
        version = next(line[9:] for line in text.splitlines() if line.startswith('Version: '))
        shutil.copy(deb, OUT / 'debs' / deb.name)
        entries.append('%s\nFilename: debs/%s\nSize: %d\nMD5sum: %s\nSHA256: %s\n'
                       % (text, deb.name, len(data), hashlib.md5(data).hexdigest(), hashlib.sha256(data).hexdigest()))
    packages = '\n'.join(entries).encode()
    files = {'Packages': packages, 'Packages.gz': gzip.compress(packages, mtime=0), 'Packages.bz2': bz2.compress(packages)}
    release = 'Origin: px86\nLabel: px86\nSuite: stable\nCodename: ios\nArchitectures: iphoneos-arm\nComponents: main\n' \
              'Description: px86 repo\nDate: %s\n' % formatdate(usegmt=True)
    for title, kind in (('MD5Sum', 'md5'), ('SHA256', 'sha256')):
        release += '%s:\n' % title + ''.join(' %s %d %s\n' % (hashlib.new(kind, d).hexdigest(), len(d), n) for n, d in files.items())
    files.update(Release=release.encode(), **{'index.html': (PAGE % (URL, URL, version)).encode()})
    for name, data in files.items():
        (OUT / name).write_bytes(data)
    print('%s: %d packages' % (OUT, len(debs)))


if __name__ == '__main__':
    main()

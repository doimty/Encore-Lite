#!/usr/bin/env python3
"""Cold-launch an installed test app, distinguishing old suspended PIDs from new ones.

Use on a test device with no unsaved work. This foregrounds and terminates
the selected application if running. It never kills extensions by name.
A fresh PID is only a liveness check. Inspect the UI independently.
"""
import argparse
import io
from pathlib import Path
import plistlib
import re
import shlex
import subprocess
import tarfile
import time


def executable(helper, identifier):
    raw = subprocess.check_output([helper, 'cd /var/containers/Bundle/Application && tar -cf - */*.app/Info.plist'])
    matches = []
    with tarfile.open(fileobj=io.BytesIO(raw)) as archive:
        for member in archive:
            if not member.isfile() or not re.fullmatch(r'[0-9a-fA-F-]{36}/[^/]+[.]app/Info[.]plist', member.name):
                continue
            info = plistlib.loads(archive.extractfile(member).read())
            if info.get('CFBundleIdentifier') == identifier:
                name = info['CFBundleExecutable']
                if not name or '/' in name or name in ('.', '..'):
                    raise ValueError('Invalid executable')
                matches.append('/var/containers/Bundle/Application/' + str(Path(member.name).parent / name))
    if len(matches) != 1:
        raise ValueError(f'Expected one installation of {identifier}, found {len(matches)}')
    return matches[0]


def launch(helper, identifier, settle):
    path = executable(helper, identifier)

    def pid():
        listing = subprocess.check_output([helper, 'ps -A -o pid=,comm='], text=True)
        matches = []
        for line in listing.splitlines():
            fields = line.split(None, 1)
            if len(fields) == 2 and fields[1].removeprefix('/private') == path:
                matches.append(int(fields[0]))
        if len(matches) > 1:
            raise RuntimeError('Ambiguous running process')
        return matches[0] if matches else None

    def open_app():
        subprocess.run([helper, 'uiopen --bundleid ' + shlex.quote(identifier)], check=True)

    old = pid()
    if old:
        print(identifier, 'resuming previous process', old, flush=True)
        open_app()
        time.sleep(2)
        current = pid()
        if current == old:
            subprocess.run([helper, f'kill -TERM {old}'], check=True)
        deadline = time.monotonic() + 10
        while pid() is not None:
            if time.monotonic() > deadline:
                raise RuntimeError('Previous process did not exit. No cold launch attempted.')
            time.sleep(0.25)
        time.sleep(1)
    open_app()
    deadline = time.monotonic() + settle
    new = None
    while True:
        current = pid()
        if current == old and old is not None:
            raise RuntimeError('Previous process returned')
        if new and current != new:
            raise RuntimeError(f'Fresh process {new} exited or was replaced')
        new = current
        if time.monotonic() >= deadline:
            break
        time.sleep(0.5)
    if not new:
        raise RuntimeError('No new process found')
    print(identifier, 'fresh PID', new, 'present at', settle, 'seconds')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('bundle_id')
    parser.add_argument('--phone', type=Path, default=Path(__file__).resolve().parents[1] / 'local/takeover/phone')
    parser.add_argument('--settle', type=int, default=12)
    args = parser.parse_args()
    if args.settle < 1:
        parser.error('settle must be positive')
    launch(args.phone, args.bundle_id, args.settle)

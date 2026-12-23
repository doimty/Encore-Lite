"""Install and upgrade only the locally compiled probe. Never modify a Store app."""
from hashlib import sha256
from pathlib import Path
import plistlib
import re
import subprocess as sp
import time
import tempfile

from build_uikit import ROOT, OUTPUT, make_probe

BUNDLE = 'org.encorelite.upgradecheck'
NAME = 'EncoreUpgradeCheck'
PHONE = ROOT / 'local/takeover/phone'
OUT = OUTPUT / 'updates'


def installed():
    args = ['ideviceinstaller', 'list', '--user', '--xml', '-b', BUNDLE]
    for key in ['CFBundleIdentifier', 'CFBundleVersion', 'MinimumOSVersion', 'Container', 'Path']:
        args += ['-a', key]
    entries = plistlib.loads(sp.check_output(args))
    if len(entries) > 1 or any(item['CFBundleIdentifier'] != BUNDLE for item in entries):
        raise RuntimeError('Unrecognized installation')
    return entries[0] if entries else None


def verify(build, target, path, prior):
    item = installed()
    if not item or item['CFBundleVersion'] != str(build) or item['MinimumOSVersion'] != f'{target}.0':
        raise RuntimeError(f'Unexpected installed metadata for build {build}')
    container = item['Container']
    app = item['Path']
    if not re.fullmatch(r'(/private)?/var/mobile/Containers/Data/Application/[A-F0-9-]{36}', container):
        raise ValueError('Unexpected probe data container')
    if not re.fullmatch(r'(/private)?/var/containers/Bundle/Application/[A-F0-9-]{36}/EncoreUpgradeCheck.app', app):
        raise ValueError('Unexpected probe path')
    expected = sha256((path / NAME / 'Payload' / (NAME + '.app') / NAME).read_bytes()).hexdigest()
    sp.run([PHONE, f'uiopen --bundleid {BUNDLE}'], check=True)
    for _ in range(15):
        time.sleep(0.5)
        data = sp.run([PHONE, f'cat {container}/Documents/EncoreResult.plist'], capture_output=True)
        if data.returncode:
            continue
        result = plistlib.loads(data.stdout)
        if result['pid'] not in prior and result['target'] == target:
            break
    else:
        raise RuntimeError('No fresh launch report')
    (path / 'result.plist').write_bytes(data.stdout)
    actual = sp.check_output([PHONE, f'sha256sum {app}/{NAME}'], text=True).split()[0]
    added = list(result['methods'].values()).count('EncoreUIKit16.dylib')
    checks = result['checks']
    if (expected != actual or not result['ok'] or len(result['methods']) != 51
            or added != (51 if target >= 17 else 0) or len(checks) != (14 if target >= 17 else 0)
            or not all(checks.values()) or not result['os'].startswith('16.')):
        raise RuntimeError(f'Unexpected probe results for build {build}')
    print(f'Build {build}, target {target}, PID {result["pid"]}, {added} additions, '
          f'{len(checks)} checks, unchanged executable', flush=True)
    prior.add(result['pid'])
    # iOS defers a replacement while the old build is foregrounded.
    sp.run([PHONE, 'uiopen --bundleid com.apple.Preferences'], check=True)
    time.sleep(1)


def main():
    with tempfile.TemporaryDirectory() as work:
        tests = []
        for build, target in enumerate([16, 18, 16], 1):
            path = Path(work) / str(build)
            if make_probe(path, target, update_build=build) != BUNDLE:
                raise RuntimeError('Wrong fixture identifier')
            tests.append((build, target, path))
        if installed():
            raise RuntimeError('Probe already installed, leaving it untouched')
        prior = set()
        created = False
        try:
            for build, target, path in tests:
                sp.run(['ideviceinstaller', 'upgrade' if created else 'install', path / (NAME + '.ipa')], check=True)
                created = True
                verify(build, target, path, prior)
                OUT.mkdir(parents=True, exist_ok=True)
                (OUT / f'{build}.plist').write_bytes((path / 'result.plist').read_bytes())
        finally:
            if created and installed():
                sp.run(['ideviceinstaller', 'uninstall', BUNDLE], check=True)
                if installed():
                    raise RuntimeError('Probe removal failed')


if __name__ == '__main__':
    main()

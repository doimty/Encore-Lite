#!/usr/bin/env python3
"""Newer Objective-C methods apps call without checking: the selector side of crash_risk.py.

  selector_risk.py [--out FILE]

A method added after iOS 16 is not an import, so a missing one shows up only as "unrecognized selector". Candidates
are selectors named in an app binary that the SDK headers declare as added in an iOS release after 16.x and no later
than that binary's minimum (so its code does not check first), and that no class on the phone implements once the
usual frameworks are loaded.
"""
import argparse
import json
import plistlib
import re
import struct
import subprocess
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PHONE = ROOT / 'local/takeover/phone'
FRAMEWORKS = ('Foundation UIKit QuartzCore CoreGraphics AVFoundation AVFAudio AVKit Photos PhotosUI MapKit WebKit '
              'StoreKit AuthenticationServices UserNotifications CoreLocation Contacts ContactsUI PassKit SafariServices '
              'LinkPresentation CoreImage Metal MetalKit Vision Speech Network CoreMedia HealthKit WidgetKit '
              'BackgroundTasks PencilKit CoreBluetooth CoreMotion EventKit EventKitUI MessageUI CoreSpotlight Intents').split()


def version(text):
    parts = text.split('.')
    return int(parts[0]) * 100 + (int(parts[1]) if len(parts) > 1 else 0)


def header_selectors():
    """{selector: (iOS version added, 'Framework.Class')} for methods and properties declared after iOS 16."""
    sdk = Path(subprocess.check_output(['xcrun', '--show-sdk-path'], text=True).strip())
    found = {}
    available = re.compile(r'(?:API_AVAILABLE\([^;{]*?\bios\((\d+(?:\.\d+)?)\)|NS_AVAILABLE_IOS\((\d+)_(\d+)\))')

    def added(text):
        m = available.search(text)
        if not m:
            return None
        return version(m.group(1) if m.group(1) else '%s.%s' % (m.group(2), m.group(3)))

    def put(selector, v, owner):
        if selector not in found or v < found[selector][0]:
            found[selector] = (v, owner)

    for name in FRAMEWORKS:
        dirs = [sdk / 'System/iOSSupport/System/Library/Frameworks' / (name + '.framework') / 'Headers',
                sdk / 'System/Library/Frameworks' / (name + '.framework') / 'Headers']
        headers = next((d for d in dirs if d.is_dir()), None)
        if headers is None:
            continue
        for header in headers.glob('*.h'):
            text = re.sub(r'//[^\n]*|/\*.*?\*/', ' ', header.read_text(errors='replace'), flags=re.S)
            owner, outer = name, None
            # Statements: @interface lines end at a newline, declarations at ';'.
            pending = ''
            for chunk in re.split(r'(@interface[^\n]*|@protocol[^\n;]*(?=\n)|@end|;)', text):
                if chunk.startswith('@interface') or chunk.startswith('@protocol'):
                    owner = name + '.' + chunk.split()[1].split('(')[0].split('<')[0].split(':')[0]
                    outer = added(pending) or added(chunk)
                    pending = ''
                    continue
                if chunk == '@end':
                    owner, outer, pending = name, None, ''
                    continue
                if chunk != ';':
                    pending = chunk
                    continue
                statement, pending = pending.strip(), ''
                v = added(statement) or outer
                if v is None or v < 1700:
                    continue
                at = statement.rfind('@property')
                if at >= 0:
                    body = available.split(statement[at:])[0]
                    body = re.sub(r'\b(API_|NS_|CF_|__)[A-Z_]+(\([^()]*(\([^()]*\))?[^()]*\))?', ' ', body)
                    block = re.search(r'\(\s*\^\s*(\w+)\s*\)', body)
                    words = re.findall(r'\w+', body)
                    prop = block.group(1) if block else (words[-1] if words else None)
                    if prop:
                        getter = re.search(r'getter\s*=\s*(\w+)', body)
                        put(getter.group(1) if getter else prop, v, owner)
                        if 'readonly' not in body:
                            put('set%s%s:' % (prop[0].upper(), prop[1:]), v, owner)
                    continue
                method = re.search(r'(?:^|\n)\s*[-+]\s*\(', statement)
                if method:
                    body = re.sub(r'\b(API_|NS_|CF_|__)[A-Z_]+(\([^()]*(\([^()]*\))?[^()]*\))?', ' ', statement[method.start():])
                    while re.search(r'\([^()]*\)', body):
                        body = re.sub(r'\([^()]*\)', ' ', body)
                    parts = re.findall(r'(\w+)\s*:', body)
                    if parts:
                        put(''.join(p + ':' for p in parts), v, owner)
                    else:
                        words = re.findall(r'\w+', body)
                        if words:
                            put(words[0], v, owner)
    return found


def method_names(path):
    """Strings of __objc_methname: selectors the binary defines or sends."""
    data = path.read_bytes()
    if data[:4] != b'\xcf\xfa\xed\xfe':
        return set()
    ncmds = struct.unpack_from('<I', data, 16)[0]
    off = 32
    names = set()
    for _ in range(ncmds):
        cmd, size = struct.unpack_from('<II', data, off)
        if cmd == 0x19:
            for i in range(struct.unpack_from('<I', data, off + 64)[0]):
                s = off + 72 + i * 80
                if data[s:s + 16].rstrip(b'\0') == b'__objc_methname':
                    length, fileoff = struct.unpack_from('<Q', data, s + 40)[0], struct.unpack_from('<I', data, s + 48)[0]
                    names |= {n.decode(errors='replace') for n in data[fileoff:fileoff + length].split(b'\0') if n}
        off += size
    return names


def minimum(app, binary):
    bundle = binary.parent
    while bundle != app.parent and not (bundle / 'Info.plist').exists():
        bundle = bundle.parent
    info = plistlib.loads((bundle / 'Info.plist').read_bytes())
    return version(str(info.get('MinimumOSVersion') or info.get('MinimumOSVersion', '17.0')))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--out', type=Path, default=ROOT / 'build/survey/selector-risk.json')
    a = ap.parse_args()
    newer = header_selectors()
    print('%d selectors added after iOS 16 in the SDK headers' % len(newer))
    used = defaultdict(set)     # selector -> {(app, binary)}
    for work in sorted((ROOT / 'local/rewrite').iterdir()):
        if not (work / 'decrypted/Payload').is_dir():
            continue
        app = next((work / 'decrypted/Payload').glob('*.app'))
        for binary in app.rglob('*'):
            if not binary.is_file() or binary.is_symlink():
                continue
            with open(binary, 'rb') as fh:
                if fh.read(4) != b'\xcf\xfa\xed\xfe':
                    continue
            low = minimum(app, binary)
            for selector in method_names(binary):
                if selector in newer and newer[selector][0] <= low:
                    used[selector].add((work.name, str(binary.relative_to(app))))
    listing = ''.join(s + '\n' for s in sorted(used))
    subprocess.run([str(PHONE), 'cat > /private/var/tmp/selectors.txt'], input=listing.encode(), check=True)
    load = ['/System/Library/Frameworks/%s.framework/%s' % (n, n) for n in FRAMEWORKS]
    out = subprocess.run([str(PHONE), '/usr/local/bin/encore-modern-load %s nosel:/private/var/tmp/selectors.txt 2>/dev/null'
                          % ' '.join(load)], capture_output=True, text=True).stdout
    gaps = [l[6:] for l in out.splitlines() if l.startswith('nosel ')]
    if used and not gaps and 'nosel' not in out:
        raise SystemExit('the phone check produced nothing: %r' % out[-500:])
    rows = [dict(selector=s, added=newer[s][0], owner=newer[s][1], where=sorted(used[s])) for s in gaps]
    a.out.parent.mkdir(parents=True, exist_ok=True)
    a.out.write_text(json.dumps(rows, indent=1))
    for r in sorted(rows, key=lambda r: r['owner']):
        print('%-48s %-42s %s' % (r['owner'][:48], r['selector'][:42],
                                  ','.join(sorted({x.split('.')[-1] for x, _ in r['where']}))))
    print('%d selectors named by apps, %d newer ones implemented by no class on the phone' % (len(used), len(rows)))


if __name__ == '__main__':
    main()

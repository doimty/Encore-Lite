#!/usr/bin/env python3
"""Check first launch, rollback, and reactivation from copied probe reports."""
from argparse import ArgumentParser
from pathlib import Path
import plistlib

PLUGIN = 'EncoreUIKit16.dylib'
CHECKS = set('action attachment caret edge haptics image input keyboard lists paging rtfd scroll spring timing'.split())


def require(condition, message):
    if not condition:
        raise ValueError(message)


def verify(enabled, disabled, restored):
    os_versions = set()
    for target in (16, 17, 18, 26):
        reports = []
        for folder in (enabled, disabled, restored):
            report = plistlib.loads((folder / f'{target}.plist').read_bytes())
            require(report['target'] == target, f'Wrong target in {folder}/{target}.plist')
            os_versions.add(report['os'])
            reports.append(report)
        require(len({r['pid'] for r in reports}) == 3, f'Stale report for iOS {target}')
        first, baseline, last = reports
        methods = baseline['methods']
        require(len(methods) == 51, f'Incomplete selector list for iOS {target}')
        require(not set(methods.values()) & {PLUGIN, 'unknown'}, f'Invalid baseline for iOS {target}')
        require(not baseline['checks'], f'Unexpected exercise during rollback on iOS {target}')
        expected = {key: PLUGIN if target >= 17 and value == 'missing' else value
                    for key, value in methods.items()}
        for report in (first, last):
            require(report['methods'] == expected, f'Wrong method provider on iOS {target}')
            require(report['ok'], f'Probe failed for iOS {target}')
            checks = report['checks']
            require(set(checks) == (CHECKS if target >= 17 else set()) and all(checks.values()),
                    f'Incomplete or failing behavior checks for iOS {target}')
        added = list(expected.values()).count(PLUGIN)
        print(f'iOS {target} target passed before and after rollback ({added} additions, {len(last["checks"])} checks)')
    require(len(os_versions) == 1 and next(iter(os_versions)).startswith('16.'), 'Unexpected host OS')


if __name__ == '__main__':
    parser = ArgumentParser(description=__doc__)
    for stage in ('enabled', 'disabled', 'restored'):
        parser.add_argument(stage, type=Path, help='Directory with 16.plist, 17.plist, 18.plist and 26.plist')
    args = parser.parse_args()
    verify(args.enabled, args.disabled, args.restored)

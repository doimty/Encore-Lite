#!/usr/bin/env python3
"""Run scripts/modern/foundation/tests/main.swift against the seam sources on the Mac.

The seam is compiled natively (module EncoreFoundationSeam, no ABI-name trick, macOS SDK Foundation underneath) together with
the test file and executed, which checks the *logic* of the ports (discretization schedules, relative formatting, code unit
views, transform tracking, progress accounting, predicates) against the real Foundation; it cannot check the iOS 16 ABI.

    scripts/modern/foundation/host_test.py [--out /tmp/fseam/host]
"""
import argparse
import os
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE))
import build_foundation_seam as seam  # noqa: E402


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--out', default='/tmp/fseam/host')
    args = ap.parse_args()
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    sdk = subprocess.check_output(['xcrun', '--show-sdk-path'], text=True).strip()
    generated = seam.generate_upstream()
    sources = sorted(seam.SEAM_SOURCES.glob('*.swift')) + sorted(generated.glob('*.swift'))
    test = HERE / 'tests/main.swift'
    cmd = ['swiftc', '-sdk', sdk, '-O', '-target', 'arm64-apple-macosx13.0', '-module-name', seam.MODULE,
           '-enable-experimental-feature', 'ModuleSelector', '-suppress-warnings', '-D', 'FOUNDATION_FRAMEWORK',
           '-D', 'ENCORE_HOST_TEST']
    for v in ('6.0.2', '6.1', '6.2', '6.3', '6.4', '6.4.2'):
        cmd += ['-Xfrontend', '-define-availability', '-Xfrontend', f'FoundationPreview {v}:macOS 15.0, iOS 18.0']
    # The Tj thunks and weak trampolines are ABI glue for iOS 16; the host build does not need (and would shadow) them.
    exe = out / 'seam_host_test'
    cmd += [*map(str, sources), str(test), '-o', str(exe)]
    print('+', ' '.join(cmd)[:200], flush=True)
    subprocess.run(cmd, check=True)
    sys.exit(subprocess.run([str(exe)]).returncode)


if __name__ == '__main__':
    main()

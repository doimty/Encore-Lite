"""Check SwiftUI protocol identity on an iOS 16 device with EncoreModern installed."""
from pathlib import Path
import subprocess as sp
import sys
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
from apple_platform import target_platform
from test_swift_clients import run

if __name__ == '__main__':
    with tempfile.TemporaryDirectory() as directory:
        binary = Path(directory) / 'view-identity'
        sp.run(['clang', '-target', 'arm64-apple-ios16.0-macabi', HERE / 'ViewIdentity.c',
                '-o', binary], check=True)
        target_platform(binary, device=True)
        sp.run(['codesign', '-fs', '-', binary], check=True)
        sp.run(['codesign', '--verify', '--strict', binary], check=True)
        run(ROOT / 'local/takeover/phone', None, [binary], False)

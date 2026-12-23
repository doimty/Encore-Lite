#!/usr/bin/env python3
"""Build the app-neutral variant without private glyph assets or dummy symbol exports."""
from pathlib import Path
from hashlib import sha256
import subprocess
import tempfile
import sys
import build_local_compat as base

OUT = base.ROOT / 'build/mobile'
OUT.mkdir(parents=True, exist_ok=True)
with tempfile.TemporaryDirectory(dir=OUT) as tmp:
    lib = base.compile_all(Path(tmp), mobile=True, diagnostics=[Path(d).resolve() for d in sys.argv[1:]])
    exports = set(subprocess.check_output(['nm', '-gjU', lib], text=True).splitlines())
    required = {line.split()[0] for folder in ('intents', 'mobile', 'widgets')
                for line in (base.SHIMS / folder / 'aliases.txt').read_text().splitlines() if line.strip()}
    required.update((base.SHIMS / 'mobile/ui-imports.txt').read_text().split())
    if len(sys.argv) == 1:
        data = lib.read_bytes()
        for marker in (b'EncoreApps unsupported', b'EncoreApps callback', b'EncoreViewTrace', b'LoginScaffold',
                       b'MessageInputUITextView', b'ChatCollectionViewCell', b'ELGraph ',
                       b'ELWindow ', b'ELScene ', b'ELAsset ', b'encoreNoteTrace'):
            if marker in data:
                raise ValueError(f'Diagnostic code in release build: {marker!r}')
    required.update({'_$ss20__StaticArrayStorageCN', '_swift_getTypeByMangledNameInContext2',
                     '_$s10AppIntents18LiveActivityIntentMp', '_$s10AppIntents18LiveActivityIntentPAA06SystemE0Tb'})
    missing = required - exports
    if missing:
        raise ValueError(sorted(missing))
    subprocess.run(['codesign', '--verify', '--strict', lib], check=True)
    print(sha256(lib.read_bytes()).hexdigest(), len(exports), 'exports')
    lib.replace(OUT / 'EncoreApps16.dylib')

"""Read the named providers and weak flags of locally linked test clients."""
from pathlib import Path
import re
import subprocess


def client_linkage(binary):
    libraries = {}
    for line in subprocess.check_output(['otool', '-L', binary], text=True).splitlines()[1:]:
        path = line.strip().split(' (compatibility version', 1)[0]
        name = Path(path).name.split('.', 1)[0]
        if name in libraries and path != libraries[name]:
            raise ValueError(f'Ambiguous provider {name}')
        libraries[name] = path
    entries = []
    listing = subprocess.check_output(['dyld_info', '-imports', binary], text=True)
    for line in listing.splitlines():
        if not line.lstrip().startswith('0x'):
            continue
        match = re.fullmatch(r'\s*0x[\da-fA-F]+\s+(\S+)\s+(\[weak-import\]\s+)?\(from ([^)]+)\)\s*', line)
        if not match:
            raise ValueError(f'Unexpected dyld_info import in {binary}: {line}')
        name, weak, provider = match.groups()
        entries.append(dict(name=name, weak=bool(weak), leaf=provider, libpath=libraries.get(provider)))
    if not entries:
        raise ValueError(f'No imports found in client {binary}')
    return dict(ord_libs=list(libraries.values()), entries=entries)

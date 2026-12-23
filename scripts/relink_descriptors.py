"""Relink missing Swift requirements on a previously built local compatibility target.

The compatibility library must already be linked. Use only UI requirements and
complete Section adapters with matching exported implementations. The build's signing step
must run on the resulting copy.
"""
import argparse
import pathlib
import subprocess

import macho


def relink(data, library, exports):
    info = macho.parse_imports(data)
    ordinal = info['ord_libs'].index(library) + 1
    changes = []
    sections = [e for e in info['entries'] if e['leaf'] == 'SwiftUI' and
                e['name'].startswith('_$s7SwiftUI7SectionV')]
    # Keep the system Section accessible inside the bridge. Rename only the
    # namespace of the client imports, preserving the chained-fixup offsets.
    if '_$s7EncoreX7SectionVMa' in exports:
        for entry in sections:
            target = entry['name'].replace('7SwiftUI', '7EncoreX', 1)
            if target not in exports:
                raise ValueError('incomplete Section adapter for ' + target)
            start = entry['name_offset']
            end = start + len(target)
            if data[start:end] != entry['name'].encode():
                raise ValueError('inconsistent import table for Section')
            data[start:end] = target.encode()
            macho.set_import_ordinal(data, entry, ordinal)
            changes.append(target)
    for entry in info['entries']:
        name = entry['name']
        if (entry['leaf'] in ('SwiftUI', 'UIKit') and entry['weak'] and
                name.endswith(('Tl', 'Tq', 'Tn')) and name in exports):
            macho.set_import_ordinal(data, entry, ordinal)
            changes.append(name)
    return changes


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=pathlib.Path)
    parser.add_argument('output', type=pathlib.Path)
    parser.add_argument('--compat', required=True)
    parser.add_argument('--library', required=True)
    parser.add_argument('--reexports', type=pathlib.Path, help='Verified symbols re-exported from the iOS 16 Swift UIKit overlay')
    args = parser.parse_args()
    if args.source.resolve() == args.output.resolve():
        parser.error('choose a separate build output')
    symbols = set(subprocess.check_output(['nm', '-gjU', args.compat], text=True).splitlines())
    if args.reexports:
        symbols.update(name for name in args.reexports.read_text().splitlines()
                       if name.startswith('_$s5UIKit'))
    source = bytearray(args.source.read_bytes())
    for name in relink(source, args.library, symbols):
        print('linked', name)
    args.output.write_bytes(source)

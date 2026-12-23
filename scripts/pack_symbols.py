"""Compile local symbol masks for a compatibility build. Do not check the generated assets in."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile


def package(bundle, output):
    catalog = json.loads(subprocess.check_output(['assetutil', '--info', bundle / 'Assets.car']))
    names = sorted({row['Name'] for row in catalog if row.get('AssetType') == 'Vector Glyph'
                    and row.get('Name', '').startswith('OpenAI/Symbols/')})
    if not names:
        raise ValueError('No symbol assets in the selected catalog')
    with tempfile.TemporaryDirectory() as work:
        work = Path(work)
        source = Path(__file__).with_name('render_symbols.m')
        renderer = work / 'render'
        subprocess.run(['clang', '-fobjc-arc', '-framework', 'AppKit', source, '-o', renderer], check=True)
        manifest = work / 'names.json'
        manifest.write_text(json.dumps(names))
        subprocess.run([renderer, bundle.resolve(), manifest, work], check=True)
        packed = bytearray()
        entries = []
        for i, name in enumerate(names):
            path = work / f'{i}.png'
            if not path.exists():
                continue
            raw = path.read_bytes()
            entries.append(f'    {{{json.dumps(name)}, {len(packed)}, {len(raw)}}},')
            packed.extend(raw)
        if not entries:
            raise ValueError('None of the requested symbols could be rendered')
        with output.open('w') as out:
            out.write('#include <string.h>\n#include <stdint.h>\nstatic const unsigned char bytes[] = {\n')
            for i in range(0, len(packed), 32):
                out.write(','.join(map(str, packed[i:i+32])) + ',\n')
            out.write('};\nstatic const struct {const char *name; int start, length;} entries[] = {\n')
            out.write('\n'.join(entries))
            out.write("""
};
const unsigned char *encore_symbol(const char *name, intptr_t *length) {
    int lo = 0, hi = sizeof entries / sizeof entries[0];
    while (lo < hi) {
        int mid = (lo + hi) / 2, cmp = strcmp(name, entries[mid].name);
        if (!cmp) {
            *length = entries[mid].length;
            return bytes + entries[mid].start;
        }
        if (cmp > 0) lo = mid + 1; else hi = mid;
    }
    *length = 0;
    return NULL;
}
""")
        print(f'Packaged {len(entries)} glyphs, {len(packed)} bytes')


if __name__ == '__main__':
    if len(sys.argv) != 3:
        sys.exit('Usage: pack_symbols.py ASSETS.bundle OUTPUT.c')
    package(Path(sys.argv[1]), Path(sys.argv[2]))

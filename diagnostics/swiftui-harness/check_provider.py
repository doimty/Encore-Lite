"""Check a required SwiftUI binding with the modern framework already loaded."""
from pathlib import Path
import re
import subprocess as sp
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'scripts'))
from test_stock_sdk import declaration  # noqa: E402
from client_linkage import client_linkage  # noqa: E402

SYMBOLS = (
    '_$s7SwiftUI17EnvironmentValuesV18listSectionSpacingAA04ListfG0VSgvpMV',
    '_$s7SwiftUI19UIViewRepresentableP14_layoutOptionsyAA013_PlatformViewd6LayoutF0V0C4TypeQzFZTq',
    '_$s7SwiftUI29UIViewControllerRepresentableP14_layoutOptionsyAA013_PlatformViewe6LayoutG0V0cD4TypeQzFZTq',
    '_$s7SwiftUI5ShapeP23layoutDirectionBehaviorAA06LayouteF0OvgTq',
)
MODERN = '/usr/lib/encore27/SwiftUI.framework/SwiftUI'
SYSTEM = '/System/Library/Frameworks/SwiftUI.framework/SwiftUI'
PHONE = ROOT / 'local/takeover/phone'


def check(work, symbol):
    source = work / 'Layout.s'
    source.write_text('.section __DATA_CONST,__const\n.p2align 3\n.globl _layoutRef\n_layoutRef:\n.quad ' + symbol + '\n')
    obj = work / 'Layout.o'
    sp.run(['clang', '-target', 'arm64-apple-ios16.0', '-c', source, '-o', obj], check=True)
    binaries = []
    for name, path in [('Modern', MODERN), ('Stock', SYSTEM)]:
        tbd = work / 'SwiftUI.tbd'
        declaration(tbd, path, symbol)
        out = work / (name + '.dylib')
        sp.run(['xcrun', 'ld', '-arch', 'arm64', '-platform_version', 'ios', '16.0', '16.0',
                '-fixup_chains', '-dylib', '-install_name', '@loader_path/' + out.name,
                obj, tbd, '-o', out], check=True)
        sp.run(['codesign', '-fs', '-', out], check=True)
        entries = client_linkage(out)['entries']
        if [(e['name'], e['libpath'], e['weak']) for e in entries] != [(symbol, path, False)]:
            raise RuntimeError('Incorrect client binding')
        binaries.append(out)
    dest = sp.check_output([PHONE, 'mktemp -d /usr/local/bin/provider.XXXXXXXX'], text=True).strip()
    if not re.fullmatch('/usr/local/bin/provider[.][A-Za-z0-9]{8}', dest):
        raise RuntimeError('Unexpected temporary directory')
    try:
        for binary in binaries:
            sp.run([PHONE, f'cat > {dest}/{binary.name}'], input=binary.read_bytes(), check=True)
        result = sp.check_output([PHONE, f'/usr/local/bin/encore-modern-load {MODERN} '
                                  f'{dest}/Modern.dylib {dest}/Stock.dylib'], text=True)
        print(result)
        for name in (MODERN, dest + '/Modern.dylib'):
            if not re.search('dlopen ' + re.escape(name) + r' -> 0x[1-9a-fA-F]', result):
                raise RuntimeError('Modern provider control failed')
        stock = result.split('dlopen ' + dest + '/Stock.dylib -> ', 1)[-1]
        if 'Symbol not found: ' + symbol not in stock or SYSTEM not in stock:
            raise RuntimeError('Stock loader behavior changed')
    finally:
        sp.run([PHONE, f'cd {dest} && rm -f Stock.dylib Modern.dylib && rmdir {dest}'], check=True)


if __name__ == '__main__':
    for symbol in SYMBOLS:
        with tempfile.TemporaryDirectory() as directory:
            check(Path(directory), symbol)

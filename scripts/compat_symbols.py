"""Resolve local Swift implementations before linking fallback symbols."""
from pathlib import Path
import re
import subprocess


def swiftui_name(symbol):
    # Swift abbreviates repeated module/type names in conformances. Map only
    # known spellings, then require an exact match in the local import list.
    if re.match(r'^_\$s11EncoreViews(19ReplaceSymbolEffect|21AutomaticSymbolEffect|19SymbolEffectOptions)', symbol):
        return (symbol.replace('11EncoreViews', '7Symbols')
                .replace('VAA0dE0AAMc', 'VAA0cD0AAMc')
                .replace('05MagicC0', '05MagicB0').replace('05wholeD0', '05wholeC0'))
    for old, new in [
        ('7SwiftUI0C0AAMc', 'AA0C0AAMc'),
        ('7SwiftUI04ViewF0AAMc', 'AA04ViewF0AAMc'), ('7SwiftUI0E0AAMc', 'AA0E0AAMc'),
        ('7SwiftUI0F0AAMc', 'AA0F0AAMc'), ('7SwiftUI12ViewModifierAAMc', 'AA12ViewModifierAAMc'),
        ('7SwiftUI04ViewE0AAMc', 'AA04ViewE0AAMc'), ('11EncoreViews', '7SwiftUI'),
        ('7SwiftUI4ViewAAMc', 'AA4ViewAAMc'), ('V3key7SwiftUI0C10', 'V3keyAA0C10'),
        ('V9modifiers7SwiftUI14', 'V9modifiersAA14')
    ]:
        symbol = symbol.replace(old, new)
    return symbol


def resolve(shims, baseline, work, *, mobile=False):
    code = '\n'.join(path.read_text() for path in sorted((shims / 'subviews').glob('*.swift')))
    code += '\n' + (shims / 'extensions/ext.swift').read_text()
    opaque = re.findall(r'@_silgen_name\("([^"]+)"\)\s+public func (encore\w+)\b', code)
    overrides = re.findall(r'mapped_name\("([^"]+)"\)\s+public nonisolated func (encore\w+)\b', code)
    symbols = []
    for name in ['views.o', 'ext.o']:
        symbols.extend(subprocess.check_output(['nm', '-gjU', work / name], text=True).splitlines())
    symbols.extend(re.findall(r'__asm__\("([^"]+)"\)', (shims / 'subviews/Traits.c').read_text()))
    stubs = (baseline / 'encorecompat/stubs.s').read_text()
    mobile_targets = set((shims / 'mobile/ui-imports.txt').read_text().split()) if mobile else set()
    aliases = []
    for symbol in symbols:
        target = swiftui_name(symbol)
        if symbol.endswith('QOMQ'):
            for original, function in opaque:
                if f'{len(function)}{function}' in symbol:
                    target = '_' + original + 'QOMQ'
        if symbol.endswith('lF'):
            for original, function in overrides:
                if function in symbol:
                    target = '_' + original
        start = stubs.find('.globl ' + target + '\n')
        if start < 0 and target not in mobile_targets and not target.endswith(('ContainerValueKeyP07defaultD00D0QzvgZTq', '09ContainerA3KeyPTl')):
            continue
        if target != symbol:
            aliases.append(f'.globl {target}\n.set {target}, {symbol}\n')
        if start >= 0:
            end = stubs.find('.p2align', start)
            stubs = stubs[:start] + (stubs[end:] if end >= 0 else '')
    (work / 'stubs.s').write_text(stubs)
    (work / 'aliases.s').write_text(''.join(aliases) + (shims / 'subviews/Version.s').read_text())
    print(f'Mapped {len(aliases)} compatibility symbols')

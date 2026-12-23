#!/usr/bin/env python3
"""Generate shims/mobile/UIKitSelectorTable.inc.

Lists every Objective-C instance method and property accessor that the newest
UIKit headers mark as available from iOS 17 on, for classes that already exist
on iOS 16. UIKitSelectors.m adds a neutral stand-in for each one the running
UIKit lacks, so an app that calls a newer API gets a no-op (or the last value
set) instead of "unrecognized selector".

    python3 scripts/gen_uikit_selectors.py   # needs the macOS SDK with iOSSupport UIKit
"""
import re
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / 'shims/mobile/UIKitSelectorTable.inc'
SDK = Path(subprocess.check_output(['xcrun', '--show-sdk-path'], text=True).strip())
HEADERS = SDK / 'System/iOSSupport/System/Library/Frameworks/UIKit.framework/Headers'
MIN_IOS = 17

# Return kinds, matched by UIKitSelectors.m.
VOID, OBJECT, INTEGER, DOUBLE, POINT, SIZE, RECT, INSETS, SET_OBJECT, SET_INTEGER, GET_OBJECT, GET_INTEGER, BOOLEAN, SET_BOOL, GET_BOOL = range(15)

STRUCTS = {'CGPoint': POINT, 'CGSize': SIZE, 'CGRect': RECT, 'UIEdgeInsets': INSETS,
           'NSDirectionalEdgeInsets': INSETS, 'UIOffset': POINT}
SCALARS = {'BOOL', 'bool', 'NSInteger', 'NSUInteger', 'int', 'unsigned', 'long', 'NSTimeInterval_', 'UIColor_'}
DOUBLES = {'CGFloat', 'double', 'float', 'NSTimeInterval'}
# Traits are handled by shims/mobile/Trait*.m and Swift; NSObject categories are too broad.
SKIP_CLASSES = {'NSObject', 'UITraitCollection', 'UIMutableTraits'}
SKIP_SELECTORS = re.compile(r'TraitChange|^init|^new|^dealloc|^copy|^mutableCopy')


def strip_comments(text):
    text = re.sub(r'/\*.*?\*/', '', text, flags=re.S)
    return re.sub(r'//[^\n]*', '', text)


def availability(statement):
    """Minimum iOS version in API_AVAILABLE(... ios(N) ...), or None."""
    m = re.search(r'API_AVAILABLE\(([^;]*?)\)\s*(?:API_|NS_|;|$)', statement + ';')
    for m in re.finditer(r'API_AVAILABLE\(((?:[^()]|\([^()]*\))*)\)', statement):
        i = re.search(r'\bios\((\d+)', m.group(1))
        if i:
            return int(i.group(1))
    return None


def enum_and_struct_names():
    enums, structs = set(), set()
    for path in HEADERS.glob('*.h'):
        text = strip_comments(path.read_text(errors='ignore'))
        enums.update(re.findall(r'typedef\s+(?:NS_ENUM|NS_OPTIONS|NS_CLOSED_ENUM|UIKIT_EXTERN_ENUM)\s*\([^,]+,\s*(\w+)\)', text))
        enums.update(re.findall(r'typedef\s+NS_(?:ENUM|OPTIONS)\(\s*[^,]+,\s*(\w+)\s*\)', text))
        structs.update(re.findall(r'typedef\s+struct\b[^;{]*\{[^}]*\}\s*(\w+)\s*;', text, flags=re.S))
    return enums, structs


def classify(type_text, enums, structs):
    """Return one of the kinds above for a value of this C type, or None if unsure."""
    t = re.sub(r'\b(const|nullable|nonnull|_Nullable|_Nonnull|__kindof|_Null_unspecified|__strong|__weak|unsafe_unretained)\b', '', type_text).strip()
    if t in ('void',):
        return VOID
    if '*' in t or t.startswith('id') or '^' in t or t in ('instancetype', 'Class', 'SEL'):
        return OBJECT
    if t in STRUCTS:
        return STRUCTS[t]
    if t in DOUBLES:
        return DOUBLE
    if t in ('BOOL', 'bool'):
        return BOOLEAN
    if t in SCALARS or t in enums or re.fullmatch(r'u?int\d+_t', t):
        return INTEGER
    return None


def parse_header(path, enums, structs, results):
    text = strip_comments(path.read_text(errors='ignore'))
    cls = None
    protocol = False
    buf = ''
    attribute_line = ''     # an `UIKIT_EXTERN API_AVAILABLE(...)` line just above an @interface
    category_version = None  # availability of the category being walked
    for raw in text.splitlines():
        line = raw.strip()
        if not line or line.startswith('#'):
            continue
        if not buf and not line.startswith('@') and 'API_' in line and not line.endswith(';'):
            attribute_line = line
            continue
        m = re.match(r'@interface\s+(\w+)\s*(?:[:(].*)?$', line)
        if m and not buf:
            cls, protocol = m.group(1), False
            # Members of a category on an existing class inherit the category's availability.
            category_version = availability(attribute_line) if '(' in line.split('@interface', 1)[1] and not line.rstrip().endswith('()') else None
            attribute_line = ''
            continue
        if re.match(r'@protocol\s+\w+', line) and not line.endswith(';'):
            protocol = True
            continue
        if line.startswith('@end'):
            cls, protocol, buf, category_version = None, False, '', None
            continue
        if cls is None or protocol:
            continue
        buf += ' ' + line
        if not line.endswith(';') and not line.endswith('{'):
            continue
        statement, buf = buf.strip(), ''
        ver = availability(statement)
        if ver is None:
            ver = category_version
        if ver is None or ver < MIN_IOS or 'API_UNAVAILABLE(ios' in statement:
            continue
        prop = re.match(r'@property\s*(\(([^)]*)\))?\s*(.+?)\b(\w+)\s*(?:API_|NS_|UIKIT_|;)', statement)
        if prop:
            attrs = prop.group(2) or ''
            ptype, name = prop.group(3).strip(), prop.group(4)
            kind = classify(ptype, enums, structs)
            if kind is None or kind == VOID:
                continue
            getter = re.search(r'getter\s*=\s*(\w+)', attrs)
            getter = getter.group(1) if getter else name
            readonly = 'readonly' in attrs
            if 'class' in [a.strip() for a in attrs.split(',')]:
                continue
            setter_attr = re.search(r'setter\s*=\s*(\w+:)', attrs)
            setter = setter_attr.group(1) if setter_attr else 'set' + name[0].upper() + name[1:] + ':'
            get_kind = {OBJECT: GET_OBJECT, INTEGER: GET_INTEGER, BOOLEAN: GET_BOOL}.get(kind, kind)
            set_kind = {OBJECT: SET_OBJECT, INTEGER: SET_INTEGER, BOOLEAN: SET_BOOL}.get(kind, VOID)
            results.append((cls, getter, getter, get_kind))
            if not readonly:
                results.append((cls, setter, getter, set_kind))
            continue
        meth = re.match(r'-\s*\(([^)]*(?:\([^)]*\)[^)]*)*)\)\s*(.*?)(?:API_|NS_|UIKIT_|;)', statement)
        if meth:
            rtype, rest = meth.group(1), meth.group(2).strip()
            kind = classify(rtype, enums, structs)
            if kind is None:
                continue
            selector = ''.join(re.findall(r'(\w+)\s*:', rest)) and ''.join(p + ':' for p in re.findall(r'(\w+)\s*:', rest))
            if not selector:
                selector = rest.split()[0] if rest else ''
            if not selector or SKIP_SELECTORS.search(selector):
                continue
            kind = INTEGER if kind == BOOLEAN else kind
            results.append((cls, selector, selector, kind))


def main():
    enums, structs = enum_and_struct_names()
    results = []
    for path in sorted(HEADERS.glob('*.h')):
        parse_header(path, enums, structs, results)
    seen, rows = set(), []
    for cls, selector, getter, kind in results:
        if (SKIP_SELECTORS.search(selector) or (cls, selector) in seen or cls in SKIP_CLASSES
                or not re.match(r'^[a-z][A-Za-z0-9_]*:?', selector) or selector.startswith(('NS_', 'UI_', 'API_'))
                or re.match(r'^[a-z]*[A-Z_]{4,}', getter)):
            continue
        seen.add((cls, selector))
        rows.append(f'    {{"{cls}", "{selector}", "{getter}", {kind}}},')
    OUT.write_text('// Generated by scripts/gen_uikit_selectors.py from the SDK UIKit headers. Do not edit.\n'
                   '// {class, selector, getter (storage key), kind}\n' + '\n'.join(rows) + '\n')
    print(f'{len(rows)} selectors for {len({r[0] for r in results})} classes -> {OUT}')


if __name__ == '__main__':
    main()

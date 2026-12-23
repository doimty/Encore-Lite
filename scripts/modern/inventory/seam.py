"""Seam table: imports of ported images that resolve to kept (or absent, unported) libraries."""
import collections
import re

import common as c
import policy

UNBOUND = ('<self>', '<dynamic-lookup>', '<main-executable>')


# --------------------------------------------------------------------------
# where is a symbol defined on iOS 27 (provider + its re-export chain)?
# --------------------------------------------------------------------------
_loc_cache = None


def _locs():
    global _loc_cache
    if _loc_cache is None:
        _loc_cache = c.load_json(c.CACHE + '/locate27.json', {}) or {}
    return _loc_cache


def locate(provider, wanted):
    """{symbol: [defined_in_install_path, 'SEG.sect']} for symbols found in provider or its re-export chain.

    Extracts each image of the chain temporarily and reads its defined external symbols."""
    import os
    import shutil
    cache = _locs().setdefault(provider, {})
    todo = {w for w in wanted if w not in cache}
    if todo:
        seen, queue = set(), [provider]
        while queue and todo:
            img = queue.pop(0)
            if img in seen:
                continue
            seen.add(img)
            try:
                f = c.extract(c.DSC27, img)
            except RuntimeError:
                continue
            try:
                d = c.Dump(f)
                got = d.defined(todo)
                for n, sec in got.items():
                    cache[n] = [img, sec]
                todo -= set(got)
                queue.extend(p for k, p in d.deps if k == 'reexport')
            finally:
                shutil.rmtree(os.path.dirname(f), ignore_errors=True)
        for w in todo:
            cache[w] = ['', '']
        c.dump_json(c.CACHE + '/locate27.json', _loc_cache)
    return {w: cache[w] for w in wanted}


# --------------------------------------------------------------------------
# clustering
# --------------------------------------------------------------------------
_PREFIXES = re.compile(
    r'^(type metadata accessor for|nominal type descriptor for|opaque type descriptor for|protocol descriptor for|'
    r'protocol conformance descriptor for|protocol witness table accessor for|protocol witness table for|'
    r'lazy protocol witness table accessor for type|method descriptor for|async function pointer to|dispatch thunk of|'
    r'associated type descriptor for|base conformance descriptor for|associated conformance descriptor for|'
    r'value witness table for|full type metadata for|type metadata for|property descriptor for|default override of|'
    r'generic pre-specialization <[^>]*> of|enum case for|variable initialization expression of|'
    r'one-time initialization function for|reflection metadata \w+ descriptor for|class metadata base offset for|'
    r'metaclass for|merged|outlined \w+ of|default associated conformance accessor for|'
    r'nominal type descriptor runtime record for|canonical specialized generic type metadata for|'
    r'(?:lazy )?(?:cache )?variable for type metadata for)\s+')


def swift_type_of(d):
    """Best-effort 'Module.Type' from a demangled swift symbol."""
    if not d:
        return ''
    s = d
    for _ in range(3):
        s = _PREFIXES.sub('', s)
        s = re.sub(r'^(static|class)\s+', '', s)
    s = re.sub(r'\(extension in [^)]*\):', '', s)
    s = re.sub(r'^<[^>]*>\s*', '', s)
    s = re.sub(r'<<opaque return type of ', '', s)
    for m in re.finditer(r'(?<![\w.])([A-Za-z_]\w{2,}|os)\.((?:[A-Z_]\w*))', s):
        mod, typ = m.group(1), m.group(2)
        return mod + '.' + typ
    m = re.search(r'(?<![\w.])([A-Za-z_]\w{2,})\.([a-z_]\w*)', s)
    return m.group(1) if m else ''


def c_prefix(name):
    n = name.lstrip('_')
    words = re.findall(r'[A-Z]+(?![a-z])|[A-Z][a-z0-9]+|[a-z0-9]+', n)
    if not words:
        return n
    w0 = words[0]
    if len(words) > 1 and (len(w0) <= 3 or w0.islower() or w0.isupper()):
        return w0 + words[1]
    return w0


def cluster_of(name, kind, demangled, provider_leaf):
    if name.startswith(('_OBJC_CLASS_$_', '_OBJC_METACLASS_$_', '_OBJC_EHTYPE_$_')):
        return 'objc:' + name.split('$_', 1)[1]
    if name.startswith('_OBJC_IVAR_$_'):
        return 'objc:' + name.split('$_', 1)[1].split('.')[0]
    if demangled and demangled != name:
        t = swift_type_of(demangled)
        if t:
            return 'swift:' + t
        return 'swift:' + provider_leaf
    return 'c:' + c_prefix(name)


# --------------------------------------------------------------------------
# rows
# --------------------------------------------------------------------------
def build(cl, importers, keep_paths, label):
    """Seam rows for `importers` (list of ported image paths) against the closure's decisions.

    Returns (seam_rows, absent_rows, unbound_rows, internal_stats)."""
    dec = cl.decision
    per = collections.defaultdict(lambda: {'imp': set(), 'weak': True})      # (name, provider)
    for x in importers:
        for n, prov, w in cl.imports_of(x):
            e = per[(n, prov)]
            e['imp'].add(x)
            e['weak'] = e['weak'] and w
    ported_set = set(cl.ported())
    keys = [k for k in per if k[1] not in ported_set]
    names = [k[0] for k in keys]
    dem = c.demangle_many(names)

    # locate definitions per provider
    by_prov = collections.defaultdict(set)
    for n, p in keys:
        if p not in UNBOUND and not p.startswith('<ordinal'):
            by_prov[p].add(n)
    loc = {}
    for p, wanted in by_prov.items():
        loc[p] = locate(p, wanted)

    idx = c.ios16_symbol_index()
    rows, absent, unbound = [], [], []
    for (n, p) in sorted(keys, key=lambda k: (k[1], k[0])):
        e = per[(n, p)]
        d = dec.get(p)
        eq = c.ios16_equiv(p) if p not in UNBOUND else None
        defined_in, section = ('', '')
        if p in loc:
            defined_in, section = loc[p].get(n, ['', ''])
        kind = c.classify_kind(n, dem.get(n), section or None)
        has16 = None
        if eq:
            has16 = n in c.ios16_exports_via(eq)
        anywhere = [x for x in idx.get(n, [])][:3]
        leafp = c.leaf(p)
        row = {
            'symbol': n, 'demangled': dem.get(n, ''), 'kind': kind,
            'provider': p, 'provider_leaf': leafp,
            'defined_in': defined_in, 'section': section,
            'provider_status': (d['status'] if d else 'unknown'),
            'provider_on_ios16': bool(eq), 'ios16_provider_path': eq or '',
            'ios16_exports': bool(has16),
            'ios16_elsewhere': anywhere if (not has16 and anywhere) else [],
            'n_importers': len(e['imp']),
            'importers': sorted(c.leaf(i) for i in e['imp']),
            'weak_everywhere': e['weak'],
            'kind_group': c.kind_group(kind),
            'cluster': cluster_of(n, kind, dem.get(n), leafp),
            'tier': label,
        }
        if p in UNBOUND or p.startswith('<ordinal'):
            unbound.append(row)
        elif not eq:
            absent.append(row)           # provider absent on iOS 16 and not ported
        else:
            rows.append(row)
    return rows, absent, unbound

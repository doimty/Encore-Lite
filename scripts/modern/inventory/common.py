"""Shared helpers for the EncoreModern port inventory.

Everything here is read-only against the dyld shared caches / tbd export lists.
Apple bytes (extracted images) only ever live under WORK (build/modern/...) and
are deleted by gen_inventory.py when it finishes; only derived text is kept.
"""
import collections
import json
import os
from pathlib import Path
import re
import struct
import subprocess
import sys

HOME = os.path.expanduser('~')
REPO = str(Path(__file__).resolve().parents[3])
DSC27 = os.environ.get('ENCORE_IOS27_CACHE') or REPO + '/local/ios27/dyld_shared_cache_arm64e'
DSC16 = os.environ.get('ENCORE_IOS16_CACHE') or REPO + '/local/ios16/dyld_shared_cache_arm64'
TBD16 = str(Path(__file__).resolve().parent.parent.parent.parent / 'build/sdk131/ios16_tbds')
OUT = REPO + '/build/modern/inventory'
WORK = OUT + '/work'          # extracted Apple dumps (temporary)
CACHE = OUT + '/cache'        # derived text caches (kept)
DOC = REPO + '/docs/modern/inventory.md'

sys.path.insert(0, REPO + '/scripts')

MH_MAGIC_64 = 0xFEEDFACF
LC_SEGMENT_64, LC_SYMTAB, LC_DYSYMTAB = 0x19, 0x2, 0xB
LC_LOAD_DYLIB, LC_ID_DYLIB = 0xC, 0xD
LC_LOAD_WEAK_DYLIB, LC_REEXPORT_DYLIB = 0x80000018, 0x8000001F
LC_LAZY_LOAD_DYLIB, LC_LOAD_UPWARD_DYLIB = 0x20, 0x80000023
DYLIB_CMDS = {LC_LOAD_DYLIB: 'load', LC_LOAD_WEAK_DYLIB: 'weak', LC_REEXPORT_DYLIB: 'reexport',
              LC_LAZY_LOAD_DYLIB: 'lazy', LC_LOAD_UPWARD_DYLIB: 'upward'}


def run(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, errors='replace', **kw)


def leaf(path):
    b = os.path.basename(path)
    if b.endswith('.dylib'):
        b = b[:-6]
        if '.' in b:
            b = b.split('.', 1)[0]
    return b


def safe(path):
    return path.strip('/').replace('/', '__')


# --------------------------------------------------------------------------
# dyld shared cache wrappers (ipsw)
# --------------------------------------------------------------------------
_images27 = None


def images27():
    """All iOS 27 cache image install paths (ordered)."""
    global _images27
    if _images27 is None:
        p = CACHE + '/images27.txt'
        if os.path.exists(p):
            _images27 = open(p).read().split('\n')
            _images27 = [x for x in _images27 if x]
        else:
            out = run(['ipsw', 'dyld', 'info', DSC27, '--dylibs']).stdout
            _images27 = [m.group(1) for m in re.finditer(r'^\s*\d+:\s+\([^)]*\)\s+(/\S+)\s*$', out, re.M)]
            os.makedirs(CACHE, exist_ok=True)
            open(p, 'w').write('\n'.join(_images27) + '\n')
    return _images27


def macho_loads(dsc, path):
    """[(kind, install_path)] dylib load commands of a cache image, in ordinal order.
    Uses ipsw (no extraction)."""
    out = run(['ipsw', 'dyld', 'macho', dsc, path, '--loads']).stdout
    res = []
    for m in re.finditer(r'^\d+:\s+(LC_\w+)\s+(/\S+)', out, re.M):
        lc = m.group(1)
        k = {'LC_LOAD_DYLIB': 'load', 'LC_LOAD_WEAK_DYLIB': 'weak', 'LC_REEXPORT_DYLIB': 'reexport',
             'LC_LAZY_LOAD_DYLIB': 'lazy', 'LC_LOAD_UPWARD_DYLIB': 'upward'}.get(lc)
        if k:
            res.append((k, m.group(2)))
    return res


def dsc_importers(dsc, path):
    """Install paths of cache images that directly link `path` (ipsw 'imports', DSC section only)."""
    out = run(['ipsw', 'dyld', 'imports', dsc, path]).stdout
    res, sec = [], None
    for line in out.splitlines():
        line = line.strip()
        if line.startswith('In DSC'):
            sec = 'dsc'
        elif line.startswith('In FileSystem') or line.startswith('In '):
            sec = 'other'
        elif line.startswith('/') and sec == 'dsc':
            res.append(line)
    return res


def extract(dsc, path, dest_root=None):
    """Extract one image; returns the dump path (flat file inside its own dir)."""
    d = os.path.join(dest_root or WORK, safe(path))
    f = os.path.join(d, os.path.basename(path))
    if not os.path.exists(f):
        os.makedirs(d, exist_ok=True)
        r = run(['ipsw', 'dyld', 'extract', dsc, path, '-o', d])
        if not os.path.exists(f):
            raise RuntimeError('extract failed for %s: %s' % (path, r.stderr[-300:] or r.stdout[-300:]))
    return f


def sym_sections(dsc, image_path):
    """{symbol: segsect} for every named symbol in a cache image (ipsw symaddr).
    segsect looks like '__TEXT.__text'; '' when unknown."""
    out = run(['ipsw', 'dyld', 'symaddr', dsc, '--image', image_path]).stdout
    res = {}
    for line in out.splitlines():
        m = re.match(r'^0x[0-9a-fA-F]+:\t\(([^)]*)\)\t(.*)\t[^\t]*$', line)
        if m:
            res.setdefault(m.group(2), m.group(1))
    return res


# --------------------------------------------------------------------------
# Mach-O dump parsing (thin arm64/arm64e, nlist based)
# --------------------------------------------------------------------------
class Dump:
    """Imports / load commands / strings of an extracted dyld-cache image."""

    def __init__(self, path):
        self.path = path
        with open(path, 'rb') as f:
            self.data = f.read()
        d = self.data
        if struct.unpack_from('<I', d, 0)[0] != MH_MAGIC_64:
            raise ValueError('not a thin 64-bit Mach-O: ' + path)
        ncmds = struct.unpack_from('<I', d, 16)[0]
        off = 32
        self.deps = []        # [(kind, path)] in ordinal order
        self.install = None
        self.sections = []    # (segname, sectname, offset, size)
        symtab = dysym = None
        for _ in range(ncmds):
            cmd, size = struct.unpack_from('<II', d, off)
            if cmd in DYLIB_CMDS:
                nameoff = struct.unpack_from('<I', d, off + 8)[0]
                nm = d[off + nameoff: off + size].split(b'\0', 1)[0].decode()
                self.deps.append((DYLIB_CMDS[cmd], nm))
            elif cmd == LC_ID_DYLIB:
                nameoff = struct.unpack_from('<I', d, off + 8)[0]
                self.install = d[off + nameoff: off + size].split(b'\0', 1)[0].decode()
            elif cmd == LC_SYMTAB:
                symtab = struct.unpack_from('<IIII', d, off + 8)
            elif cmd == LC_DYSYMTAB:
                dysym = struct.unpack_from('<IIIIIIII', d, off + 8)
            elif cmd == LC_SEGMENT_64:
                nsects = struct.unpack_from('<I', d, off + 64)[0]
                so = off + 72
                for _s in range(nsects):
                    sect = d[so:so + 16].split(b'\0', 1)[0].decode()
                    seg = d[so + 16:so + 32].split(b'\0', 1)[0].decode()
                    addr, ssize, soff = struct.unpack_from('<QQI', d, so + 32)
                    self.sections.append((seg, sect, soff, ssize))
                    so += 80
            off += size
        self.symtab, self.dysym = symtab, dysym

    def imports(self):
        """[(name, ordinal, weak)] undefined external symbols."""
        symoff, nsyms, stroff, strsize = self.symtab
        iundef, nundef = self.dysym[4], self.dysym[5]
        d = self.data
        res = []
        for i in range(iundef, iundef + nundef):
            strx, ntype, nsect, ndesc, nval = struct.unpack_from('<IBBHQ', d, symoff + 16 * i)
            end = d.index(b'\0', stroff + strx)
            name = d[stroff + strx:end].decode('utf-8', 'replace')
            res.append((name, (ndesc >> 8) & 0xFF, bool(ndesc & 0x40)))
        return res

    def defined(self, wanted=None):
        """{symbol: 'SEG.sect'} for symbols this image defines (external preferred; local ones are a
        fallback because the cache builder leaves some exported aliases non-external)."""
        symoff, nsyms, stroff, strsize = self.symtab
        d = self.data
        ext, loc = {}, {}
        for strx, ntype, nsect, ndesc, nval in struct.iter_unpack('<IBBHQ', d[symoff: symoff + 16 * nsyms]):
            if (ntype & 0x0E) != 0x0E or nsect == 0 or nsect > len(self.sections):
                continue
            end = d.index(b'\0', stroff + strx)
            name = d[stroff + strx:end].decode('utf-8', 'replace')
            if wanted is not None and name not in wanted:
                continue
            seg, sect = self.sections[nsect - 1][:2]
            (ext if ntype & 1 else loc)[name] = seg + '.' + sect
        for k, v in loc.items():
            ext.setdefault(k, v)
        return ext

    def cstrings(self, sect_names=('__cstring', '__objc_methname', '__objc_classname')):
        out = []
        for seg, sect, soff, ssize in self.sections:
            if sect in sect_names and soff:
                blob = self.data[soff:soff + ssize]
                out.extend(s.decode('utf-8', 'replace') for s in blob.split(b'\0') if s)
        return out


def resolve_ordinal(deps, ordinal):
    """Install path for a two-level-namespace library ordinal (1-based)."""
    if 1 <= ordinal <= len(deps):
        return deps[ordinal - 1][1]
    return {0: '<self>', 254: '<dynamic-lookup>', 255: '<main-executable>'}.get(ordinal, '<ordinal %d>' % ordinal)


# --------------------------------------------------------------------------
# iOS 16 export lists (tbd): multi-document, reexport aware, ObjC aware
# --------------------------------------------------------------------------
_tbd_loaded = False
T_SYMS = {}        # install path -> set(symbol)   (own exports only)
T_REEX = {}        # install path -> [reexported install paths]
T_BY_LEAF = {}     # basename -> install path of the document that is the "main" one
_tbd_global = None


def _split_list(text):
    return [x.strip().strip("'\"") for x in text.replace('\n', ' ').split(',') if x.strip().strip("'\"")]


_images16 = None


def images16():
    """All iOS 16 cache image install paths (authoritative; _cache_images.txt is incomplete)."""
    global _images16
    if _images16 is None:
        p = CACHE + '/images16.txt'
        if os.path.exists(p):
            _images16 = [x for x in open(p).read().split('\n') if x]
        else:
            out = run(['ipsw', 'dyld', 'info', DSC16, '--dylibs']).stdout
            _images16 = [m.group(1) for m in re.finditer(r'^\s*\d+:\s+\([^)]*\)\s+(/\S+)\s*$', out, re.M)]
            os.makedirs(CACHE, exist_ok=True)
            open(p, 'w').write('\n'.join(_images16) + '\n')
    return _images16


_KEY_RE = re.compile(r'^\s*(?:-\s+)?(symbols|objc-classes|objc-eh-types|objc-ivars|weak-symbols|'
                     r'thread-local-symbols|libraries)\s*:\s*\[(.*?)\]', re.S | re.M)


def _parse_tapi(text):
    got = []
    for doc in text.split('--- !tapi-tbd')[1:]:
        m = re.search(r"^install-name:\s*'?([^'\n]+)'?", doc, re.M)
        if not m:
            continue
        ipath = m.group(1).strip()
        got.append(ipath)
        syms = T_SYMS.setdefault(ipath, set())
        reex = T_REEX.setdefault(ipath, [])
        rpos = doc.find('reexported-libraries:')
        epos = doc.find('\nexports:')
        sections = []
        if rpos >= 0:
            sections.append(('reex', doc[rpos:epos if epos > rpos else len(doc)]))
        if epos >= 0:
            sections.append(('exp', doc[epos:]))
        for kind, body in sections:
            for km in _KEY_RE.finditer(body):
                key, items = km.group(1), _split_list(km.group(2))
                if key == 'libraries':
                    if kind == 'reex':
                        reex.extend(items)
                    continue
                if kind != 'exp':
                    continue
                if key in ('symbols', 'weak-symbols', 'thread-local-symbols'):
                    syms.update(items)
                elif key == 'objc-classes':
                    for c in items:
                        syms.add('_OBJC_CLASS_$_' + c)
                        syms.add('_OBJC_METACLASS_$_' + c)
                elif key == 'objc-eh-types':
                    for c in items:
                        syms.add('_OBJC_EHTYPE_$_' + c)
                elif key == 'objc-ivars':
                    for c in items:
                        syms.add('_OBJC_IVAR_$_' + c)
        T_BY_LEAF.setdefault(os.path.basename(ipath), ipath)
    return got


T_GENERATED = set()   # install paths whose export list we generated with `ipsw dyld tbd`


def _load_tbds():
    global _tbd_loaded
    if _tbd_loaded:
        return
    _tbd_loaded = True
    by_base = collections.defaultdict(list)
    for p in images16():
        by_base[os.path.basename(p)].append(p)
    for fn in sorted(os.listdir(TBD16)):
        if not fn.endswith('.tbd'):
            continue
        text = open(os.path.join(TBD16, fn), errors='replace').read()
        if not text.startswith('--- !tapi-tbd'):
            base = fn[:-4]
            paths = by_base.get(base) or []
            ipath = paths[0] if paths else '/<unknown>/' + base
            T_SYMS.setdefault(ipath, set()).update(l.strip() for l in text.split('\n') if l.strip())
            T_REEX.setdefault(ipath, [])
            T_BY_LEAF.setdefault(base, ipath)
        else:
            _parse_tapi(text)
    # generated lists from earlier runs
    gdir = CACHE + '/tbd16'
    if os.path.isdir(gdir):
        for fn in sorted(os.listdir(gdir)):
            T_GENERATED.update(_parse_tapi(open(os.path.join(gdir, fn), errors='replace').read()))


def ios16_ensure(path):
    """Make sure an iOS 16 image's export list is loaded (generate it from the DSC if there is no tbd)."""
    _load_tbds()
    if path in T_SYMS and (T_SYMS[path] or T_REEX.get(path)):
        return True
    if path not in set(images16()):
        return False
    gdir = CACHE + '/tbd16'
    os.makedirs(gdir, exist_ok=True)
    out = run(['ipsw', 'dyld', 'tbd', DSC16, path, '-o', gdir])
    fn = os.path.join(gdir, os.path.basename(path) + '.tbd')
    if os.path.exists(fn):
        T_GENERATED.update(_parse_tapi(open(fn, errors='replace').read()))
        return True
    return False


def ios16_has_image(path):
    """True if `path` is an image in the iOS 16 dyld cache."""
    global _set16
    try:
        _set16
    except NameError:
        _set16 = set(images16())
    return path in _set16


def ios16_known(path):
    return ios16_has_image(path)


_reex_cache = {}


def reexports(dsc, path):
    """Install paths re-exported by a cache image (LC_REEXPORT_DYLIB), cached on disk."""
    key = ('16' if dsc == DSC16 else '27') + ':' + path
    if not _reex_cache:
        _reex_cache.update(load_json(CACHE + '/reexports.json', {}) or {})
    if key not in _reex_cache:
        _reex_cache[key] = [p for k, p in macho_loads(dsc, path) if k == 'reexport']
        dump_json(CACHE + '/reexports.json', _reex_cache)
    return _reex_cache[key]


def ios16_reexport_closure(path):
    """[path] + all transitively re-exported iOS 16 install paths."""
    _load_tbds()
    seen, order, stack = set(), [], [path]
    while stack:
        p = stack.pop(0)
        if p in seen:
            continue
        seen.add(p)
        ios16_ensure(p)
        order.append(p)
        stack.extend(reexports(DSC16, p))
    return order


def ios16_exports_via(path):
    """Union of exports of `path` and everything it re-exports on iOS 16."""
    _load_tbds()
    s = set()
    for p in ios16_reexport_closure(path):
        s |= T_SYMS.get(p, set())
    return s


def ios16_symbol_index():
    """symbol -> [install paths on iOS 16 that export it directly]."""
    global _tbd_global
    if _tbd_global is None:
        _load_tbds()
        _tbd_global = collections.defaultdict(list)
        for p, syms in T_SYMS.items():
            for s in syms:
                _tbd_global[s].append(p)
    return _tbd_global


# --------------------------------------------------------------------------
# Swift demangling + symbol kind classification
# --------------------------------------------------------------------------
def demangle_many(names):
    """{symbol: demangled} for the swift ones (xcrun swift-demangle in one batch)."""
    swift = sorted({n for n in names if re.match(r'^_?\$[sSe]|^_?\$[0-9]|^__T', n)})
    res = {}
    if not swift:
        return res
    p = subprocess.run(['xcrun', 'swift-demangle', '--compact'], input='\n'.join(swift) + '\n',
                       capture_output=True, text=True, errors='replace')
    outl = p.stdout.split('\n')
    for a, b in zip(swift, outl):
        res[a] = b
    return res


# kind vocabulary
K_FUNC, K_DATA = 'function', 'data'
K_OCCLASS, K_OCMETA = 'objc-class', 'objc-metaclass'
K_OCIVAR, K_OCEH = 'objc-ivar', 'objc-eh-type'
K_METADATA, K_NOMINAL, K_PROTO = 'swift-type-metadata', 'nominal-descriptor', 'protocol-descriptor'
K_CONF, K_WIT, K_METHDESC = 'conformance', 'witness-table', 'method-descriptor'
K_ASYNCFP, K_OTHER = 'async-function-pointer', 'other'
K_METAACC = 'swift-metadata-accessor'
K_ASSOC = 'associated-type-descriptor'
K_PROPDESC = 'property-descriptor'
K_WITACC = 'witness-table-accessor'
K_VWT = 'value-witness-table'
K_FIELD = 'reflection-descriptor'
K_DISPATCH = 'dispatch-thunk'
K_SWIFTFN, K_SWIFTVAR = 'swift-function', 'swift-variable-accessor'

_DEM_KIND = [
    (r'^type metadata accessor for ', K_METAACC),
    (r'^nominal type descriptor for |^nominal type descriptor runtime record', K_NOMINAL),
    (r'^protocol descriptor for ', K_PROTO),
    (r'^protocol conformance descriptor for ', K_CONF),
    (r'^protocol witness table for |^protocol witness table accessor for |^lazy protocol witness table', K_WIT),
    (r'^(base|associated) conformance descriptor for |^default associated conformance', K_PROTO),
    (r'^associated type descriptor for |^associated type metadata accessor for |^associated type witness table accessor', K_ASSOC),
    (r'^method descriptor for |^default override of |^method lookup function for |^class method lookup', K_METHDESC),
    (r'^dispatch thunk of ', K_DISPATCH),
    (r'^async function pointer to ', K_ASYNCFP),
    (r'^(full )?type metadata for |^type metadata (instantiation|completion|pattern)|^generic type metadata pattern|'
     r'^metaclass for |^class metadata base offset|^canonical specialized generic type metadata|'
     r'^(lazy )?(cache )?variable for type metadata|^reflection metadata|^type metadata singleton initialization', K_METADATA),
    (r'^value witness table for ', K_VWT),
    (r'^opaque type descriptor for ', K_NOMINAL),
    (r'^property descriptor for ', K_PROPDESC),
    (r'^(reflection metadata|field descriptor)', K_FIELD),
]


def classify_kind(name, demangled=None, section=None):
    """Kind of an imported symbol.

    name      : raw (underscore-prefixed) symbol
    demangled : swift-demangle output for swift symbols
    section   : '__TEXT.__text' style section of the symbol in its provider (None unknown)
    """
    if name.startswith('_OBJC_CLASS_$_'):
        return K_OCCLASS
    if name.startswith('_OBJC_METACLASS_$_'):
        return K_OCMETA
    if name.startswith('_OBJC_IVAR_$_'):
        return K_OCIVAR
    if name.startswith('_OBJC_EHTYPE_$_'):
        return K_OCEH
    if demangled and demangled != name:
        d = demangled
        for rx, k in _DEM_KIND:
            if re.search(rx, d):
                return k
        # plain entities: functions / accessors / variables
        if re.search(r'\.(getter|setter|modify|read|_modify|unsafeAddressor|unsafeMutableAddressor|init|__allocating_init)\b', d) or \
           re.search(r'\((?:.*)\)\s*(->|$)', d) or ' -> ' in d:
            return K_SWIFTFN
        if re.search(r'^\S+\.[A-Za-z_][\w]*\s*:\s', d):   # "Module.name : Type"
            return K_SWIFTVAR
        return K_SWIFTFN
    if re.match(r'^_?\$[sSe]|^_?\$[0-9]', name):
        # swift symbol that failed to demangle; use suffixes
        for suf, k in (('Ma', K_METAACC), ('Mn', K_NOMINAL), ('Mp', K_PROTO), ('Mc', K_CONF), ('MXM', K_OTHER),
                       ('WP', K_WIT), ('Wl', K_WIT), ('Tq', K_METHDESC), ('Tu', K_ASYNCFP), ('N', K_METADATA),
                       ('Mf', K_METADATA), ('Mm', K_METADATA)):
            if name.endswith(suf):
                return k
        return K_OTHER
    if section:
        if section.startswith('__TEXT.__text') or section.startswith('__TEXT.__stub') or 'stub' in section \
                or section.startswith('__TEXT.__auth_stubs'):
            return K_FUNC
        return K_DATA
    if re.match(r'^_?_Z', name):
        return K_FUNC if not name.startswith('__ZTV') and not name.startswith('__ZTI') else K_DATA
    return K_OTHER if not name.startswith('_') else 'unknown-c'


KIND_GROUP = {
    K_FUNC: 'function', K_SWIFTFN: 'function', K_SWIFTVAR: 'function', K_DISPATCH: 'function',
    K_DATA: 'data',
    K_OCCLASS: 'ObjC class', K_OCMETA: 'ObjC metaclass',
    K_METADATA: 'Swift type metadata', K_METAACC: 'Swift type metadata',
    K_NOMINAL: 'nominal descriptor',
    K_PROTO: 'protocol descriptor',
    K_CONF: 'conformance',
    K_WIT: 'witness table', K_VWT: 'witness table', K_WITACC: 'witness table',
    K_METHDESC: 'method descriptor',
    K_ASYNCFP: 'async function pointer',
}


def kind_group(kind):
    return KIND_GROUP.get(kind, 'other')


# --------------------------------------------------------------------------
# misc
# --------------------------------------------------------------------------
def dump_json(path, obj):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'w') as f:
        json.dump(obj, f, indent=1, sort_keys=False)


def load_json(path, default=None):
    if os.path.exists(path):
        with open(path) as f:
            return json.load(f)
    return default


# --------------------------------------------------------------------------
# per-image info (cached): deps, imports with resolved provider, IPC evidence
# --------------------------------------------------------------------------
IPC_C = re.compile(r'^_(xpc_(connection|endpoint|pipe|mach|activity|listener|dictionary_create_connection|'
                   r'receive_message|send_message)\w*|_xpc_\w+|bootstrap_\w+|launch_(msg|activate_socket|data_\w+)|'
                   r'mach_msg2?|mach_msg_\w+|mach_port_(allocate|construct|insert_right|request_notification|'
                   r'mod_refs)|notify_register_mach_port|mach_service\w*|vproc_\w+|_os_xpc\w*|os_state_\w+|'
                   r'sandbox_extension_\w+|tcc_\w+|xpc_set_event_stream_handler)$')
IPC_OBJC = re.compile(r'^_OBJC_CLASS_\$_(NSXPC\w+|BS(?:Service|Mach|XPC|Action|Process|Connection|Abstract|Mutable|Settings|Event)\w*|'
                      r'RBS\w+|FBS\w+|BKS\w+|CARSession\w*|LS(?:Application|Bundle)\w*|NSFileProvider\w*|NSRemote\w+|'
                      r'MCProfile\w*|XPC\w+|_UIRemote\w+|_UIAsyncInvocation)$')
IPC_SEL = ('initWithMachServiceName', 'listenerWithMachServiceName', 'serviceConnection', 'remoteObjectProxy',
           'initWithServiceName:', 'machServiceName', 'xpc_connection', 'endpointForReply', 'initWithListenerEndpoint')


def image_info(dsc, path, tag='27', keep_dump=False):
    """Cached facts about one cache image (extracts it temporarily)."""
    cf = os.path.join(CACHE, tag, safe(path) + '.json')
    got = load_json(cf)
    if got is not None:
        return got
    dump = extract(dsc, path)
    try:
        d = Dump(dump)
        imps = d.imports()
        deps = d.deps
        strings = d.cstrings()
        ipc_c = sorted({n for n, o, w in imps if IPC_C.match(n)})
        ipc_oc = sorted({n[len('_OBJC_CLASS_$_'):] for n, o, w in imps if IPC_OBJC.match(n)})
        ipc_sel = sorted({s for s in strings if any(k in s for k in IPC_SEL)})[:20]
        svc = sorted({s for s in strings if re.match(r'^com\.apple\.[A-Za-z0-9_.\-]+$', s) and
                      re.search(r'(xpc|service|server|daemon|agent|mach|\.[a-z]+d$|\.[a-z]+d\.)', s, re.I)})[:40]
        info = {
            'install': d.install or path,
            'size': os.path.getsize(dump),
            'deps': [[k, p] for k, p in deps],
            'imports': [[n, o, 1 if w else 0] for n, o, w in imps],
            'ipc_c': ipc_c, 'ipc_objc': ipc_oc, 'ipc_sel': ipc_sel, 'svc_strings': svc,
            'n_strings': len(strings),
            # runtime-loaded images (dlopen / NSBundle / soft links) that the load commands do not show
            'dlopen_paths': sorted({x for x in strings if re.match(
                r'^/(System/Library|usr/lib)/\S+\.(framework(/\S*)?|dylib|bundle(/\S*)?)$', x)})[:80],
        }
    finally:
        if not keep_dump:
            import shutil
            shutil.rmtree(os.path.dirname(dump), ignore_errors=True)
    dump_json(cf, info)
    return info


_base16 = None


def ios16_equiv(path):
    """The iOS 16 image that corresponds to an iOS 27 install path (same path, else same basename)."""
    global _base16
    if ios16_has_image(path):
        return path
    if _base16 is None:
        _base16 = collections.defaultdict(list)
        for p in images16():
            _base16[os.path.basename(p)].append(p)
    c = _base16.get(os.path.basename(path), [])
    return c[0] if len(c) == 1 else None


_loads16 = None


def loads16(path):
    """dylib load commands of an iOS 16 cache image (cached)."""
    global _loads16
    if _loads16 is None:
        _loads16 = load_json(CACHE + '/loads16.json', {}) or {}
        base = load_json(CACHE + '/loads16_baseline.json', {}) or {}
        for k, v in base.items():
            _loads16.setdefault(k, v)
    if path not in _loads16:
        _loads16[path] = macho_loads(DSC16, path)
        dump_json(CACHE + '/loads16.json', _loads16)
    return _loads16[path]


def ios16_baseline():
    """Install paths loaded by a stock UIKit app on iOS 16 (closure of UIKit/Foundation/... load commands)."""
    roots = ['/System/Library/Frameworks/UIKit.framework/UIKit',
             '/System/Library/Frameworks/Foundation.framework/Foundation',
             '/usr/lib/swift/libswiftCore.dylib', '/usr/lib/libSystem.B.dylib',
             '/System/Library/Frameworks/QuartzCore.framework/QuartzCore',
             '/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics']
    seen, st = set(), list(roots)
    while st:
        p = st.pop()
        if p in seen:
            continue
        seen.add(p)
        for k, q in loads16(p):
            if q not in seen:
                st.append(q)
    return seen

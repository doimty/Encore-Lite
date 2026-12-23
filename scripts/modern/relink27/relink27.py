#!/usr/bin/env python3
"""relink27: turn one image of the iOS 27 dyld shared cache into a standalone arm64 dylib that the
iOS 16 dyld can load next to the iOS 16 cache (EncoreModern).

The image keeps its cache layout shifted by one constant (its __TEXT start), so every
PC-relative instruction, Swift relative pointer, unwind entry and export-trie offset inside the
image stays valid. What the cache builder linked *across* images is undone:

  * data pointers (slide info v5) -> chained-fixup rebases (own image) or binds (exported
    symbols of other images, with addends);
  * direct branches into other images go through cache stub islands -> new stubs + GOT binds;
  * loads from the cache's shared GOT -> mirror pages with the same in-page offsets (only the
    ADRP immediate changes);
  * cache-merged Objective-C strings -> copies inside the dylib; method lists with direct
    selectors -> standard relative lists with selector references; uniqued protocols -> local
    copies; preoptimized method caches -> _objc_empty_cache;
  * instructions the A11 cannot execute (PAC, LDAPR, LDRA*) -> plain equivalents (Encore's
    cache/convert/dsc_a11.rewrite_words).

  relink27.py <install path in cache> <out.dylib> --id <new install name> [--map OLD=NEW ...]
"""
import argparse
import bisect
import collections
import json
import os
import struct
import subprocess
import sys
import uuid

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import codescan  # noqa: E402
import dsc  # noqa: E402
from arm64e import rewrite_words  # noqa: E402

PAGE = 0x4000
SEL_BASE_OFF = 0x1D0         # cache header field: objcOptsOffset
CHAINED_PTR_64_OFFSET = 6
IMPORT_ADDEND = 2
FLAT = 0xFE


class HeaderRoom(Exception):
    pass


def floor(x, a=PAGE):
    return x & ~(a - 1)


def ceil(x, a=PAGE):
    return (x + a - 1) & ~(a - 1)


class Pool:
    """Bytes appended to a new section; returns vm offsets relative to the pool start."""

    def __init__(self, align=8):
        self.buf = bytearray()
        self.index = {}

    def add(self, data, key=None, align=1):
        if key is not None and key in self.index:
            return self.index[key]
        while len(self.buf) % align:
            self.buf.append(0)
        off = len(self.buf)
        self.buf += data
        if key is not None:
            self.index[key] = off
        return off


class Relinker:
    def __init__(self, cache, path, install_name, path_map, never_load=frozenset()):
        self.c = cache
        self.im = cache.by_path[path].parse()
        self.install_name = install_name
        self.path_map = path_map
        self.K = self.im.text()['vm']
        self.report = collections.Counter()
        self.problems = []
        objc = cache.by_path['/usr/lib/libobjc.A.dylib'].parse()
        self.objc_ro = next((s['vm'], s['vm'] + s['vs']) for s in objc.segments if s['name'] == '__OBJC_RO')
        self.objc_rw = next((s['vm'], s['vm'] + s['vs']) for s in objc.segments if s['name'] == '__OBJC_RW')
        mm = cache.mm[cache.files[0]]
        opts_off = struct.unpack_from('<Q', mm, SEL_BASE_OFF)[0]
        opts = cache.read(0x180000000 + opts_off, 56)
        self.sel_base = 0x180000000 + struct.unpack_from('<Q', opts, 48)[0]
        self._rev = {}
        self.fixups = {}          # new vmoffset -> ('rebase', target_off, high8) | ('bind', import_index)
        self.imports = []         # (ordinal, name, addend, weak)
        self.import_index = {}
        self.text = bytearray(cache.read(self.K, self.im.text()['vs']))
        self.data = {}            # rounded segment start (cache vm) -> bytearray
        self.strings = Pool()     # in __TEXT_MOD (after stubs)
        self.stubs = bytearray()
        self.stub_for = {}
        self.dmod = Pool()        # __DATA_MOD contents
        self.dmod_fix = {}        # dmod offset -> fixup tuple with 'dmod' relative rebases resolved later
        self.selfix = []          # dmod offsets of slots to sel_registerName at load
        self.got_mirror = {}      # shared GOT page -> dmod offset of mirror page
        self.sel_slot = {}        # string bytes -> dmod offset of selector reference slot
        self.proto_copy = {}      # canonical protocol vm -> dmod offset
        self.added_weak = set()
        self.never_load = set(never_load)
        self.deps = self._deps()

    # ------------------------------------------------------------------ symbols
    def revmap(self, img):
        if img.path not in self._rev:
            m = {}
            for n, (fl, a, rx) in img.exports().items():
                if a is not None and (fl & 3) != 2:
                    m.setdefault(a, n)
            keys = sorted(m)
            self._rev[img.path] = (m, keys)
        return self._rev[img.path]

    def symbolize(self, target):
        """(image, name, addend) for a target in another image, or None."""
        img, seg = self.c.owner(target)
        if img is None:
            return None
        m, keys = self.revmap(img)
        if target in m:
            return img, m[target], 0
        i = bisect.bisect_right(keys, target) - 1
        if i >= 0:
            base = keys[i]
            o2, seg2 = self.c.owner(base)
            if o2 is img and seg2 == seg and target - base < 0x10000:
                return img, m[base], target - base
        if img.path.endswith('/libdyld.dylib') and seg == '__TEXT':
            return img, '__tlv_bootstrap', 0
        return None

    def _deps(self):
        deps = []
        for kind, p in self.im.deps:
            deps.append((kind, self.path_map.get(p, p), p))
        return deps

    def ordinal_for(self, img, name=None):
        """Two-level ordinal of the dependency that provides symbols of img."""
        paths = [orig for _, _, orig in self.deps]
        if img.path in paths:
            return paths.index(img.path) + 1
        if name is not None:
            # a dependency that exports the name itself (e.g. libc++ re-exporting libc++abi symbols)
            for i, p in enumerate(paths):
                dep = self.c.by_path.get(p)
                if dep is not None and name in dep.exports():
                    return i + 1
        # an umbrella dependency that re-exports img (transitively)
        for i, p in enumerate(paths):
            if self._reexports(p, img.path, set()):
                return i + 1
        # The cache bound this image to a library it does not list (soft-linked frameworks such as
        # SafariServices): load that library weakly so the bind is two-level and may be absent -- unless
        # loading its iOS 16 version would drag iOS 16 SwiftUI into the process; then the symbol is
        # looked up (weakly) among whatever the app itself loaded.
        if img.path in self.never_load:
            return FLAT
        self.deps.append(('weak', self.path_map.get(img.path, img.path), img.path))
        self.added_weak.add(len(self.deps))
        return len(self.deps)

    def _reexports(self, umbrella, target, seen):
        if umbrella in seen or umbrella not in self.c.by_path:
            return False
        seen.add(umbrella)
        for kind, p in self.c.by_path[umbrella].parse().deps:
            if kind == 'reexport' and (p == target or self._reexports(p, target, seen)):
                return True
        return False

    def import_of(self, img, name, addend, weak=False):
        key = (img.path if img else None, name, addend)
        if key not in self.import_index:
            ordn = self.ordinal_for(img, name) if img else FLAT
            self.import_index[key] = len(self.imports)
            self.imports.append((ordn, name, addend, weak or ordn in self.added_weak or ordn == FLAT))
        elif not weak:
            i = self.import_index[key]
            o, n, a, w = self.imports[i]
            if w and o not in self.added_weak and o != FLAT:
                self.imports[i] = (o, n, a, False)
        return self.import_index[key]

    # ------------------------------------------------------------------ helpers
    def in_ro(self, a):
        return self.objc_ro[0] <= a < self.objc_ro[1]

    def in_rw(self, a):
        return self.objc_rw[0] <= a < self.objc_rw[1]

    def string_off(self, addr):
        s = self.c.cstr(addr)
        return self.strings.add(s + b'\0', key=s)

    def sel_ref(self, string):
        """dmod offset of a selector-reference slot holding (a pointer to) string."""
        if string not in self.sel_slot:
            off = self.dmod.add(b'\0' * 8, align=8)
            self.dmod_fix[off] = ('str', self.strings.add(string + b'\0', key=string))
            self.sel_slot[string] = off
            # iOS 16 libobjc does not unique the selector slots of relative method lists outside
            # __objc_selrefs; the load-time hook (shims/modern/runtime/ModernImages.c) registers them.
            self.selfix.append(off)
        return self.sel_slot[string]

    def rd(self, vm, n):
        return self.c.read(vm, n)

    # ------------------------------------------------------------------ data pointers
    def scan_pointers(self):
        im = self.im
        for s in im.segments:
            if s['name'] in ('__TEXT', '__LINKEDIT') or not s['vs']:
                continue
            loc, tgt, h8, auth = self.c.pointers(s['vm'], s['vm'] + s['vs'])
            for l, t, hi in zip(loc.tolist(), tgt.tolist(), h8.tolist()):
                self.classify_pointer(l, t, hi)

    def classify_pointer(self, l, t, hi):
        off = l - self.K
        if t == 0:
            return
        if self.im.contains(t):
            self.fixups[off] = ('rebase', t - self.K, hi)
            self.report['rebase'] += 1
        elif self.in_ro(t):
            self.fixups[off] = ('str', self.string_off(t))
            self.report['objc-string'] += 1
        elif self.in_rw(t):
            self.fixups[off] = ('dmod', self.protocol_copy(t))
            self.report['protocol-copy'] += 1
        else:
            r = self.symbolize(t)
            if r is None and self.c.owner(t)[0] is None and not t & 7 and len(self.c.pointers(t, t + 8)[0]):
                # the address of a shared-GOT slot: the slot is placed at its cache offset
                self.got_used.add(t)
                self.fixups[off] = ('rebase', t - self.K, 0)
                self.report['pointer-to-got'] += 1
                return
            if r is None:
                self.problems.append(('unresolved-pointer', hex(l), hex(t)))
                self.report['unresolved'] += 1
                return
            img, name, addend = r
            if hi:
                self.problems.append(('tagged-bind', hex(l), name))
            self.fixups[off] = ('bind', self.import_of(img, name, addend))
            self.report['bind'] += 1

    def protocol_copy(self, canon):
        """A complete copy of a protocol object the cache builder uniqued into libobjc: inherited protocols,
        method lists, properties and extended method types. libobjc keeps the first definition of a name, so
        ours can become the canonical one, and UIKit (delegate conformance checks) and XPC (interfaces) read
        all of it."""
        if canon in self.proto_copy:
            return self.proto_copy[canon]
        size = struct.unpack_from('<I', self.rd(canon + 0x40, 4))[0]
        size = min(max(size, 0x48), 0x80)
        raw = self.rd(canon, size)
        off = self.dmod.add(bytearray(size), align=8)
        self.proto_copy[canon] = off
        blob = bytearray(size)
        blob[0x40:0x48] = raw[0x40:0x48]                     # size, flags
        objc = self.c.by_path['/usr/lib/libobjc.A.dylib']
        self.dmod_fix[off] = ('bind', self.import_of(objc, '_OBJC_CLASS_$_Protocol', 0))
        self.dmod.buf[off:off + size] = blob
        name = self.pointer_at(canon + 8)
        if name:
            self.dmod_fix[off + 8] = ('str', self.string_off(name))
        methods = 0
        for fo in range(0x10, size, 8):
            if fo == 0x40:
                continue
            t = self.pointer_at(canon + fo)
            if not t:
                continue
            if fo == 0x10:
                self.dmod_fix[off + fo] = ('dmod', self.protocol_list_copy(t))
            elif fo in (0x18, 0x20, 0x28, 0x30):
                where, count = self.protocol_methods_copy(t)
                methods += count
                self.dmod_fix[off + fo] = ('dmod', where)
            elif fo in (0x38, 0x58):
                self.dmod_fix[off + fo] = ('dmod', self.property_list_copy(t))
            elif fo == 0x50 and self.in_ro(t):               # demangledName
                self.dmod_fix[off + fo] = ('str', self.string_off(t))
        types = self.pointer_at(canon + 0x48) if size > 0x48 else 0
        if types and methods:
            array = self.dmod.add(bytearray(8 * methods), align=8)
            for i in range(methods):
                value = self.pointer_at(types + 8 * i)
                if value:
                    self.dmod_fix[array + 8 * i] = ('str', self.string_off(value))
            self.dmod_fix[off + 0x48] = ('dmod', array)
        return off

    def pointer_at(self, addr):
        loc, tgt, _, _ = self.c.pointers(addr, addr + 8)
        return int(tgt[0]) if len(tgt) and int(loc[0]) == addr else 0

    def protocol_list_copy(self, addr):
        count = struct.unpack_from('<Q', self.rd(addr, 8))[0]
        out = self.dmod.add(bytearray(8 + 8 * count), align=8)
        struct.pack_into('<Q', self.dmod.buf, out, count)
        for i in range(count):
            parent = self.pointer_at(addr + 8 + 8 * i)
            if parent:
                self.dmod_fix[out + 8 + 8 * i] = (('rebase', parent - self.K, 0) if self.im.contains(parent)
                                                  else ('dmod', self.protocol_copy(parent)))
        return out

    def method_types(self, es, entry, types_rel):
        """Type encoding of a relative method-list entry. With flag 0x20000000 (iOS 27 caches) the offset is
        from the shared cache's selector string base, like a direct selector's, not from the field."""
        return self.c.cstr(self.sel_base + types_rel if es & 0x20000000 else entry + 4 + types_rel)

    def protocol_methods_copy(self, addr):
        """Any cache method list -> a pointer-based list (protocol methods have no implementations)."""
        es, count = struct.unpack('<II', self.rd(addr, 8))
        size = es & 0xFFFC
        out = self.dmod.add(bytearray(8 + 24 * count), align=8)
        struct.pack_into('<II', self.dmod.buf, out, 24, count)
        for i in range(count):
            entry = addr + 8 + size * i
            if es & 0x80000000:
                name_rel, types_rel = struct.unpack('<ii', self.rd(entry, 8))
                if es & 0x40000000:
                    selector = self.c.cstr(self.sel_base + name_rel)
                else:
                    selector = self.c.cstr(self.pointer_at(entry + name_rel))
                types = self.method_types(es, entry, types_rel)
            else:
                selector = self.c.cstr(self.pointer_at(entry))
                types = self.c.cstr(self.pointer_at(entry + 8))
            slot = out + 8 + 24 * i
            self.dmod_fix[slot] = ('str', self.strings.add(selector + b'\0', key=selector))
            self.dmod_fix[slot + 8] = ('str', self.strings.add(types + b'\0', key=types))
        return out, count

    def property_list_copy(self, addr):
        es, count = struct.unpack('<II', self.rd(addr, 8))
        out = self.dmod.add(bytearray(8 + 16 * count), align=8)
        struct.pack_into('<II', self.dmod.buf, out, 16, count)
        for i in range(count):
            for part in (0, 8):
                value = self.pointer_at(addr + 8 + (es & 0xFFFC) * i + part)
                if value:
                    self.dmod_fix[out + 8 + 16 * i + part] = ('str', self.string_off(value))
        return out

    # ------------------------------------------------------------------ objc
    def fix_objc(self):
        im = self.im
        ii = im.section('__DATA_CONST', '__objc_imageinfo')
        self.imageinfo = ii
        objc = self.c.by_path['/usr/lib/libobjc.A.dylib']
        empty = self.import_of(objc, '__objc_empty_cache', 0)
        classes = []
        self._metas = set()
        self.synth = []     # (cls ref, kind, list address, on metaclass)
        cl = im.section('__DATA_CONST', '__objc_classlist')
        if cl:
            for i in range(cl.size // 8):
                cls = self.ptr_target(cl.addr + 8 * i)
                if cls:
                    classes.append(cls)
                    meta = self.ptr_target(cls)
                    if meta and im.contains(meta):
                        classes.append(meta)
                        self._metas.add(meta)
        lists = set()
        for cls in classes:
            # cache (0x10) -> _objc_empty_cache, vtable (0x18) -> NULL
            self.fixups[cls + 0x10 - self.K] = ('bind', empty)
            self.fixups.pop(cls + 0x18 - self.K, None)
            self.zero.add(cls + 0x18 - self.K)
            ro = self.ptr_target(cls + 0x20)
            if not ro:
                continue
            ro &= ~7
            if not im.contains(ro):
                continue
            is_meta = cls != classes[0] and cls in self._metas
            for fo, kind in ((0x20, 'methods'), (0x28, 'protocols'), (0x40, 'properties')):
                ml = self.list_target(ro + fo)
                if not ml:
                    continue
                mine = self.mine_lists(ml)
                if ml & 1:
                    self.report['relative-list-list'] += 1
                if mine:
                    self.fixups[ro + fo - self.K] = ('rebase', mine[0] - self.K, 0)
                    for extra in mine[1:]:
                        self.synth.append((('rebase', cls - self.K), kind, extra, cls in self._metas))
                elif ml & 1:
                    self.fixups.pop(ro + fo - self.K, None)
                    self.zero.add(ro + fo - self.K)
                if kind == 'methods':
                    lists.update(mine)
        cat = im.section('__DATA_CONST', '__objc_catlist')
        if cat:
            for i in range(cat.size // 8):
                c_ = self.ptr_target(cat.addr + 8 * i)
                if c_:
                    for fo in (0x10, 0x18):
                        ml = self.list_target(c_ + fo)
                        if ml:
                            lists.add(self.own_list(c_ + fo, ml))
        pl = im.section('__DATA_CONST', '__objc_protolist')
        if pl:
            for i in range(pl.size // 8):
                p = self.ptr_target(pl.addr + 8 * i)
                if p and im.contains(p):
                    for fo in (0x18, 0x20, 0x28, 0x30):
                        ml = self.list_target(p + fo)
                        if ml:
                            lists.add(self.own_list(p + fo, ml))
        lists |= self.foreign_category_lists()
        # Every list in __objc_methlist, including those reached only through Swift generic class metadata
        # patterns (UIHostingController<Content>'s ObjC overrides), which no class/category/protocol walk sees.
        lists |= self.methlist_section_lists()
        for (ref, kind, ml, meta) in self.synth:
            if kind == 'methods':
                lists.add(ml)
        for ml in lists:
            if ml:
                self.fix_method_list(ml)
        self.report['synthetic-category-lists'] = len(self.synth)

    def methlist_section_lists(self):
        sec = self.im.section('__TEXT', '__objc_methlist')
        if not sec:
            return set()
        raw = self.rd(sec.addr, sec.size)
        found, pos = set(), 0
        while pos + 8 <= sec.size:
            es, cnt = struct.unpack_from('<II', raw, pos)
            size = es & 0xFFFC
            if not es & 0x80000000 or not cnt or size < 12 or pos + 8 + size * cnt > sec.size:
                pos += 4
                continue
            found.add(sec.addr + pos)
            pos += 8 + size * cnt
        self.report['methlist-section-lists'] = len(found)
        return found

    def mine_lists(self, ml):
        """Lists of this image behind a (possibly relative-list-list) list pointer."""
        if not ml & 1:
            return [ml] if self.im.contains(ml) else []
        base = ml & ~1
        es, cnt = struct.unpack('<II', self.rd(base, 8))
        out = []
        for i in range(cnt):
            ent = struct.unpack_from('<Q', self.rd(base + 8 + 8 * i, 8))[0]
            off = ent >> 16
            if off & (1 << 47):
                off -= 1 << 48
            lst = base + 8 + 8 * i + off
            if self.im.contains(lst):
                out.append(lst)
        return out

    def foreign_category_lists(self):
        """Categories of this image that the cache builder attached to classes of other images."""
        found = set()
        for (path, name, addend), idx in list(self.import_index.items()):
            if not path or not name.startswith('_OBJC_CLASS_$_') or addend:
                continue
            img = self.c.by_path.get(path)
            ex = img.exports().get(name) if img else None
            if not ex or ex[1] is None:
                continue
            cls = ex[1]
            loc, tgt, _, _ = self.c.pointers(cls, cls + 0x28)
            ptrs = dict(zip(loc.tolist(), tgt.tolist()))
            meta = ptrs.get(cls)
            for c_, is_meta in ((cls, False), (meta, True)):
                if not c_:
                    continue
                loc, tgt, _, _ = self.c.pointers(c_ + 0x20, c_ + 0x28)
                if not len(tgt):
                    continue
                ro = int(tgt[0]) & ~7
                loc, tgt, _, _ = self.c.pointers(ro + 0x20, ro + 0x48)
                rp = dict(zip(loc.tolist(), tgt.tolist()))
                for fo, kind in ((0x20, 'methods'), (0x28, 'protocols'), (0x40, 'properties')):
                    ml = rp.get(ro + fo)
                    if not ml or not ml & 1:
                        continue
                    for lst in self.mine_lists(ml):
                        self.synth.append((('bind', idx), kind, lst, is_meta))
                        if kind == 'methods':
                            found.add(lst)
        return found

    def ptr_target(self, vm):
        f = self.fixups.get(vm - self.K)
        if f and f[0] == 'rebase':
            return f[1] + self.K
        return None

    def list_target(self, vm):
        """Target of an objc list field (method/protocol/property list). Unlike ptr_target this also sees
        relative_list_lists (preattached categories), which the cache builder places in libobjc's __OBJC_RO and
        the pointer pass therefore classified as string copies."""
        t = self.ptr_target(vm)
        if t is not None:
            return t
        loc, tgt, _, _ = self.c.pointers(vm, vm + 8)
        if len(tgt) and int(loc[0]) == vm:
            t = int(tgt[0])
            if t & 1 and self.in_ro(t & ~1):
                return t
        return None

    def own_list(self, slot, ml):
        """Resolve a relative_list_list (preattached categories) to this image's own list."""
        if not ml & 1:
            return ml if self.im.contains(ml) else None
        base = ml & ~1
        hdr = self.rd(base, 8)
        es, cnt = struct.unpack('<II', hdr)
        mine = None
        for i in range(cnt):
            ent = struct.unpack_from('<Q', self.rd(base + 8 + 8 * i, 8))[0]
            off = ent >> 16
            if off & (1 << 47):
                off -= 1 << 48
            lst = base + 8 + 8 * i + off
            if self.im.contains(lst):
                mine = lst
        if mine:
            self.fixups[slot - self.K] = ('rebase', mine - self.K, 0)
        else:
            self.fixups.pop(slot - self.K, None)
            self.zero.add(slot - self.K)
        self.report['relative-list-list'] += 1
        return mine

    def fix_method_list(self, ml):
        es, cnt = struct.unpack('<II', self.rd(ml, 8))
        if not es & 0x80000000:
            self.report['big-method-list'] += 1
            return                      # pointer-based lists are handled by the pointer pass
        direct = bool(es & 0x40000000)
        size = es & 0xFFFC
        if not self.text_has(ml, 8 + size * cnt):
            self.problems.append(('method-list-outside-text', hex(ml)))
            return
        for i in range(cnt):
            e = ml + 8 + size * i
            name_rel, types_rel, imp_rel = struct.unpack('<iii', self.rd(e, 12))
            if direct:
                sel = self.c.cstr(self.sel_base + name_rel)
            else:
                ref = e + name_rel
                t = self.ptr_target(ref)
                sel = self.c.cstr(t) if t else None
            if sel is None:
                self.problems.append(('method-name', hex(e)))
                continue
            slot = self.sel_ref(sel)
            self.text_rel[e - self.K] = ('dmod', slot)
            types = self.method_types(es, e, types_rel)
            self.text_rel[e + 4 - self.K] = ('str', self.strings.add(types + b'\0', key=types))
        new_es = (es & ~0x40000000 & ~0x20000000 & ~3)
        struct.pack_into('<I', self.text, ml - self.K, new_es)
        self.report['method-lists'] += 1
        self.report['methods'] += cnt

    def text_has(self, vm, n):
        t = self.im.text()
        return t['vm'] <= vm and vm + n <= t['vm'] + t['vs']

    # ------------------------------------------------------------------ code
    def fix_code(self):
        stats = collections.Counter()
        for s in codescan.code_sections(self.im):
            o = s.addr - self.K
            w = np.frombuffer(self.text, dtype=np.uint8)[o:o + (s.size & ~3)].view('<u4')
            w = w.copy()
            rewrite_words(w, stats)
            self.text[o:o + w.size * 4] = w.tobytes()
        self.report['a11-rewrites'] = sum(v for k, v in stats.items() if isinstance(v, int))
        for s in codescan.code_sections(self.im):
            self.fix_branches(s)
            self.fix_adrp(s)
            self.scan_far_got(s)

    @staticmethod
    def _adrp_add(adrp, add, pc):
        imm = ((adrp >> 29) & 3) | (((adrp >> 5) & 0x7FFFF) << 2)
        if imm & (1 << 20):
            imm -= 1 << 21
        return (pc & ~0xFFF) + (imm << 12) + ((add >> 10) & 0xFFF)

    def resolve_island(self, a, depth=0):
        """('addr', final) | ('objc', selector bytes, final msgSend address) | None"""
        w = struct.unpack('<4I', self.rd(a, 16))
        # adrp x16 ; add x16 ; br x16
        if (w[0] & 0x9F00001F) == 0x90000010 and (w[1] & 0xFFC003FF) == 0x91000210 and w[2] == 0xD61F0200:
            return ('addr', self._adrp_add(w[0], w[1], a))
        # adr x16 ; movz x17, #k ; add x16, x16, x17, lsl #sh ; br x16
        if ((w[0] & 0x9F00001F) == 0x10000010 and (w[1] & 0xFF80001F) == 0xD2800011
                and (w[2] & 0xFFFF03FF) == 0x8B110210 and w[3] == 0xD61F0200):
            imm = ((w[0] >> 29) & 3) | (((w[0] >> 5) & 0x7FFFF) << 2)
            if imm & (1 << 20):
                imm -= 1 << 21
            k = ((w[1] >> 5) & 0xFFFF) << (16 * ((w[1] >> 21) & 3))
            return ('addr', a + imm + (k << ((w[2] >> 10) & 0x3F)))
        # adrp x17 ; add x17 ; ldr x16, [x17] ; braa x16, x17   (authenticated GOT)
        if ((w[0] & 0x9F00001F) == 0x90000011 and (w[1] & 0xFFC003FF) == 0x91000231
                and w[2] == 0xF9400230 and w[3] == 0xD71F0A11):
            slot = self._adrp_add(w[0], w[1], a)
            loc, tgt, _, _ = self.c.pointers(slot, slot + 8)
            return ('addr', int(tgt[0])) if len(tgt) else None
        # the same, subtracting: islands above their targets (images at high cache addresses)
        if ((w[0] & 0x9F00001F) == 0x10000010 and (w[1] & 0xFF80001F) == 0xD2800011
                and (w[2] & 0xFFFF03FF) == 0xCB110210 and w[3] == 0xD61F0200):
            imm = ((w[0] >> 29) & 3) | (((w[0] >> 5) & 0x7FFFF) << 2)
            if imm & (1 << 20):
                imm -= 1 << 21
            k = ((w[1] >> 5) & 0xFFFF) << (16 * ((w[1] >> 21) & 3))
            return ('addr', a + imm - (k << ((w[2] >> 10) & 0x3F)))
        # adrp x1 ; add x1 ; b target      (objc_msgSend$selector stub)
        if ((w[0] & 0x9F00001F) == 0x90000001 and (w[1] & 0xFFC003FF) == 0x91000021
                and (w[2] & 0xFC000000) == 0x14000000):
            sel = self.c.cstr(self._adrp_add(w[0], w[1], a))
            imm = w[2] & 0x03FFFFFF
            if imm & (1 << 25):
                imm -= 1 << 26
            t = a + 8 + 4 * imm
            if depth < 4 and self.c.owner(t)[0] is None:
                r = self.resolve_island(t, depth + 1)
                if r is None or r[0] != 'addr':
                    return None
                t = r[1]
            return ('objc', sel, t)
        return None

    def fix_branches(self, s):
        pcs, tgts, bl = codescan.branches(self.c, s)
        for pc, t in zip(pcs.tolist(), tgts.tolist()):
            if self.im.contains(t):
                continue
            kind, sel, final = 'addr', None, t
            if self.c.owner(t)[0] is None:
                r = self.resolve_island(t)
                if r is None:
                    self.problems.append(('unknown-branch-target', hex(pc), hex(t)))
                    continue
                if r[0] == 'objc':
                    kind, sel, final = r
                else:
                    final = r[1]
            if kind == 'addr' and self.im.contains(final):
                self.patch_branch(pc, final - self.K, False)
                self.report['island-to-self'] += 1
                continue
            sym = self.symbolize(final)
            if sym is None:
                self.problems.append(('unresolved-call', hex(pc), hex(final)))
                continue
            self.patch_branch(pc, self.stub(sym, sel), True)
            self.report['objc-stub-calls' if sel else 'calls-via-stub'] += 1

    def stub(self, r, sel=None):
        img, name, addend = r
        key = (img.path, name, addend, sel)
        if key not in self.stub_for:
            slot = self.dmod.add(b'\0' * 8, align=8)
            self.dmod_fix[slot] = ('bind', self.import_of(img, name, addend))
            selslot = None
            if sel is not None:
                selslot = self.dmod.add(b'\0' * 8, align=8)
                self.dmod_fix[selslot] = ('str', self.strings.add(sel + b'\0', key=sel))
                self.selfix.append(selslot)
            off = len(self.stubs)
            self.stubs += b'\0' * (20 if sel is not None else 12)     # filled in emit()
            self.stub_for[key] = (off, slot, selslot)
        return ('stub', self.stub_for[key][0])

    def patch_branch(self, pc, target, is_stub):
        self.branch_patches.append((pc - self.K, target, is_stub))

    def fix_adrp(self, s):
        for apc, rd, page, users in codescan.adrp_users(self.c, s, selector_page=self.in_ro):
            if self.im.contains(page) or not users:
                # a page inside the image; users targeting other pages are impossible
                continue
            kinds = set()
            for upc, kind, target, word in users:
                if self.im.contains(target):
                    kinds.add('local')
                elif self.in_ro(target):
                    kinds.add('ro')
                else:
                    owner, _ = self.c.owner(target)
                    kinds.add('foreign' if owner is not None else 'got')
            if kinds == {'local'}:
                continue        # the page starts just before this image's data
            if kinds == {'got'}:
                # the shared-GOT page is placed at its cache offset: the code stays as it is
                for upc, kind, target, word in users:
                    self.got_used.add(target & ~7)
                self.report['adrp-got'] += 1
            elif kinds == {'ro'}:
                slots = {}
                for upc, kind, target, word in users:
                    if kind != 'add':
                        self.problems.append(('ro-load', hex(upc)))
                        continue
                    string = self.c.cstr(target)
                    slots[upc] = string
                self.ro_groups.append((apc - self.K, rd, slots))
                self.report['adrp-selector-strings'] += len(slots)
            elif kinds == {'foreign'}:
                self.problems.append(('adrp-direct-foreign', hex(apc)))
            else:
                self.problems.append(('adrp-mixed', hex(apc), sorted(kinds)))

    def scan_far_got(self, s):
        """Shared-GOT slots whose ADRP and load are too far apart for fix_adrp to pair up."""
        found = 0
        for a in set(codescan.adrp_addresses(self.c, s)):
            if a not in self.got_used and a >= self.K and self.is_got_slot(a):
                self.got_used.add(a)
                found += 1
        self.report['got-slots-far'] += found

    def is_got_slot(self, a):
        if a & 7 or self.im.contains(a) or self.c.owner(a)[0] is not None:
            return False
        if self.c.locate(a, 8) is None:
            return False
        return len(self.c.pointers(a, a + 8)[0]) > 0

    def scan_relative(self):
        """Shared-GOT slots reached through Swift relative pointers and symbolic references."""
        im = self.im
        found = 0
        skip = {'__text', '__auth_stubs', '__stubs', '__objc_stubs', '__cstring', '__oslogstring', '__ustring',
                '__unwind_info', '__eh_frame', '__gcc_except_tab'}
        for sec in im.sections:
            if not sec.size or sec.name in skip or sec.flags & 0x80000000:
                continue
            if sec.seg == '__TEXT' or sec.seg.startswith(('__DATA', '__AUTH')):
                b = self.c.read(sec.addr, sec.size)
                arr = np.frombuffer(b[:len(b) & ~3], dtype='<i4').astype(np.int64)
                pos = sec.addr + 4 * np.arange(arr.size, dtype=np.int64)
                for cand in (pos + (arr & ~1),):
                    # A slot below __TEXT cannot be placed in a dylib; such hits are string bytes read as offsets.
                    out = ~self._in_image_mask(cand) & (cand >= self.K)
                    for a in np.unique(cand[out & ((cand & 7) == 0)]).tolist():
                        if a not in self.got_used and self.is_got_slot(a):
                            self.got_used.add(a)
                            found += 1
                if sec.name == '__swift5_typeref' or sec.seg == '__TEXT':
                    # symbolic references inside mangled names: 0x02 <int32> = indirect via a GOT slot
                    arr8 = np.frombuffer(b, dtype=np.uint8)
                    idx = np.nonzero(arr8 == 2)[0]
                    idx = idx[idx + 5 <= len(b)]
                    for i in idx.tolist():
                        a = sec.addr + i + 1 + struct.unpack_from('<i', b, i + 1)[0]
                        if a not in self.got_used and self.is_got_slot(a):
                            self.got_used.add(a)
                            found += 1
        self.report['got-slots-from-metadata'] = found

    def _in_image_mask(self, arr):
        m = np.zeros(arr.shape, dtype=bool)
        for lo, hi in self.im.ranges:
            m |= (arr >= lo) & (arr < hi)
        return m

    def got_fixups(self):
        """Fixups for every used shared-GOT slot, at its cache offset."""
        for l in sorted(self.got_used):
            loc, tgt, h8, _ = self.c.pointers(l, l + 8)
            if not len(tgt):
                continue
            t = int(tgt[0])
            off = l - self.K
            if not t:
                continue
            if self.im.contains(t):
                self.fixups[off] = ('rebase', t - self.K, int(h8[0]))
            elif self.in_ro(t):
                self.fixups[off] = ('str', self.string_off(t))
            else:
                r = self.symbolize(t)
                if r is None:
                    if self.is_got_slot(t):
                        continue
                    self.problems.append(('unresolved-got', hex(l), hex(t)))
                    continue
                img, name, addend = r
                self.fixups[off] = ('bind', self.import_of(img, name, addend, weak=True))
        self.report['got-slots'] = len(self.got_used)

    # ------------------------------------------------------------------ layout + emit
    def bridge_style_metadata(self):
        """Swift 5.7 cannot decode inline QP in a style's associated Body.
        Use the framework's own concrete accessor. Match both original byte
        ranges and the opaque descriptor before assuming the 24B156 layout.
        """
        self.style_metadata = []
        if self.im.path != '/System/Library/Frameworks/SwiftUI.framework/SwiftUI':
            return
        import hashlib
        styles = [
            # DefaultButtonStyle
            (0x1145d9c, 0x11c3306, 480, '6a3444ef3a9bf416443824356c60337e2312bcb896795c12dc2521caf14a930e',
             0x193128, 208, '5f5ad8c60052b2d171c51636d88ad4832d78549a0508a04c94bc1bd4e989d5cc'),
            # TitleAndIconLabelStyle
            (0x118a8c8, 0x11e86a0, 148, 'd0759867381dc9b2713eec7a52340eff96418ec7413ccdd05e46875822f35041',
             0x22e148, 112, '8fba0353147ce47ec0b66701e60453b7cdb1cfde9c7b83e8ad51b4fc1a52ea6c'),
        ]
        for field, name, size, digest, accessor, length, code in styles:
            if (hashlib.sha256(self.text[name:name + size]).hexdigest() == digest
                    and hashlib.sha256(self.text[accessor:accessor + length]).hexdigest() == code
                    and field + struct.unpack_from('<i', self.text, field)[0] == name):
                self.style_metadata.append((name, accessor))

    def emit_style_metadata(self, tmod_vm):
        for typeref, accessor in self.style_metadata:
            # Convert the symbolic accessor argument to MetadataRequest.complete.
            pc = tmod_vm + len(self.stubs)
            delta = accessor - (pc + 4)
            if delta % 4 or not -(1 << 27) <= delta < (1 << 27):
                raise ValueError('style metadata accessor outside branch range')
            self.stubs.extend(struct.pack('<II', 0xd2800000, 0x14000000 | ((delta >> 2) & 0x3ffffff)))
            # Both the witness and opaque descriptor refer to this same name.
            struct.pack_into('<BiB', self.text, typeref, 9, pc - (typeref + 1), 0)
            self.report['style-metadata-accessors'] += 1
        self.style_metadata.clear()  # emit can retry with fewer load commands

    def adapt_witness_packs(self):
        """Swift 5.7 expects the generic witness table immediately after
        requirements. Fold out the Swift 5.9 single witness-pack shape.
        WitnessPack.c owns the corresponding argument lifetime conversion.
        """
        if self.im.path.rsplit('/', 1)[-1] not in ('SwiftUI', 'SwiftUICore'):
            return
        section = self.im.section('__TEXT', '__swift5_proto')
        if not section:
            return
        start = section.addr - self.K
        for pos in range(start, start + section.size, 4):
            desc = pos + struct.unpack_from('<i', self.text, pos)[0]
            if desc % 4 or desc < 0 or desc + 48 > len(self.text):
                continue
            flags, requirement = struct.unpack_from('<II', self.text, desc + 12)
            if (flags, requirement) != (0x1020108, 0xa0):
                continue
            kind, index, sizes, init, cache = struct.unpack_from('<IIIii', self.text, desc + 28)
            if (kind, index, sizes >> 16) != (1, 0, 3):
                continue
            # Relative pointers move eight bytes closer to the descriptor.
            struct.pack_into('<Iii', self.text, desc + 28, sizes, init + 8 if init else 0, cache + 8 if cache else 0)
            struct.pack_into('<I', self.text, desc + 12, flags & 0xffffff)
            self.report['conditional-witness-packs'] += 1

    def run(self):
        self.zero = set()
        self.text_rel = {}
        self.branch_patches = []
        self.adrp_patches = []
        self.ro_groups = []
        self.got_used = set()
        self.bridge_style_metadata()
        self.scan_pointers()
        self.fix_objc()
        self.fix_code()
        self.scan_relative()
        self.got_fixups()
        self._gather_stub_slots()
        self.adapt_witness_packs()
        return self

    def _gather_stub_slots(self):
        """Move every stub's GOT slot into one contiguous run (section __got) so the app rewriter
        recognizes call-only imports (stand-ins for functions iOS 16 lacks)."""
        base = self.dmod.add(b'\0' * (8 * len(self.stub_for)), align=8)
        moved = {}
        for i, (key, (off, slot, selslot)) in enumerate(sorted(self.stub_for.items(), key=lambda kv: kv[1][0])):
            new = base + 8 * i
            self.dmod_fix[new] = self.dmod_fix.pop(slot)
            moved[key] = (off, new, selslot)
        self.stub_for = moved
        self.stub_got = (base, 8 * len(self.stub_for))

    def emit(self, out):
        """Write the dylib; small images get fewer GOT segments / optional commands dropped until the
        load commands fit the header room the cache left before the first section."""
        for gap, lean in ((4 * PAGE, False), (1 << 40, False), (1 << 40, True)):
            self.got_gap, self.lean = gap, lean
            try:
                return self._emit(out)
            except HeaderRoom:
                self.report = collections.Counter({k: v for k, v in self.report.items()})
                continue
        raise SystemExit('load commands do not fit even in lean mode: %s' % self.im.path)

    def _emit(self, out):
        im, K = self.im, self.K
        text = im.text()
        text_end = text['vm'] + text['vs'] - K
        # ---- selector slots for direct selector-string addresses in code
        # ADRPs that reach the same ADD (two paths into one block) must share a slot page and slot numbers.
        merged = []
        for apc, rd, slots in self.ro_groups:
            adrps, uses = [apc], dict(slots)
            for other in [g for g in merged if uses.keys() & g[1].keys()]:
                merged.remove(other)
                adrps += other[0]
                uses.update(other[1])
            merged.append((adrps, uses))
        ro_slot_pages = []
        for adrps, slots in merged:
            if len(slots) > 512:
                raise ValueError('selector slot page overflow: %d' % len(slots))
            page_off = self.dmod.add(b'\0' * 0x1000, align=0x1000)
            ro_slot_pages.append(page_off)
            for n, (upc, string) in enumerate(slots.items()):
                slot = page_off + 8 * n
                self.dmod_fix[slot] = ('str', self.strings.add(string + b'\0', key=string))
                self.selfix.append(slot)
        # categories: the image's own + synthetic ones for lists the cache builder pre-attached elsewhere
        catlist = []
        orig_cat = im.section('__DATA_CONST', '__objc_catlist')
        if orig_cat:
            for i in range(orig_cat.size // 8):
                t = self.ptr_target(orig_cat.addr + 8 * i)
                if t:
                    catlist.append(('rebase', t - K, 0))
        if not getattr(self, '_synth_done', False):
            self._synth_cats = []
            groups = collections.OrderedDict()
            for ref, kind, ml, meta in self.synth:
                key = (ref, len([1 for k in groups if k[0] == ref]))
                # one category per (class, list) keeps it simple: each carries a single list
                cat = self.dmod.add(b'\0' * 0x38, align=8)
                self.dmod_fix[cat] = ('str', self.strings.add(b'EncoreModern\0', key=b'EncoreModern'))
                self.dmod_fix[cat + 8] = ref if ref[0] == 'bind' else ('rebase', ref[1], 0)
                fo = {'methods': 0x18 if meta else 0x10, 'protocols': 0x20,
                      'properties': 0x30 if meta else 0x28}[kind]
                self.dmod_fix[cat + fo] = ('rebase', ml - K, 0)
                self._synth_cats.append(cat)
            self._synth_done = True
        for cat in self._synth_cats:
            catlist.append(('dmod', cat))
        catlist_off = self.dmod.add(b'\0' * (8 * len(catlist)), align=8) if catlist else None
        for i, f in enumerate(catlist):
            self.dmod_fix[catlist_off + 8 * i] = f
        selfix_off = self.dmod.add(b'\0' * (8 * len(self.selfix)), align=8)
        info_off = self.dmod.add(b'\0' * 8, align=8)
        for i, s in enumerate(self.selfix):
            self.dmod_fix[selfix_off + 8 * i] = ('dmod', s)
        # ---- new segments right after __TEXT
        tmod_vm = ceil(text_end)
        self.emit_style_metadata(tmod_vm)
        stubs_size = len(self.stubs)
        strings_vm = tmod_vm + ceil(stubs_size, 16)
        tmod_size = ceil(strings_vm - tmod_vm + len(self.strings.buf))
        dmod_vm = tmod_vm + tmod_size
        dmod_size = ceil(len(self.dmod.buf) or 8)

        def where(kind, val):
            if kind == 'str':
                return strings_vm + val
            if kind == 'dmod':
                return dmod_vm + val
            if kind == 'stub':
                return tmod_vm + val
            raise ValueError(kind)

        # ---- stubs
        def adrp_ldr(pc, tgt, reg):
            imm = ((tgt & ~0xFFF) - (pc & ~0xFFF)) >> 12
            adrp = 0x90000000 | reg | ((imm & 3) << 29) | (((imm >> 2) & 0x7FFFF) << 5)
            ldr = 0xF9400000 | (reg << 5) | reg | (((tgt & 0xFFF) >> 3) << 10)
            return adrp, ldr

        for (path, name, addend, sel), (off, slot, selslot) in self.stub_for.items():
            pc = tmod_vm + off
            words = []
            if selslot is not None:
                words += adrp_ldr(pc, dmod_vm + selslot, 1)
            words += adrp_ldr(pc + 4 * len(words), dmod_vm + slot, 16)
            words.append(0xD61F0200)
            struct.pack_into('<%dI' % len(words), self.stubs, off, *words)
        # ---- branch patches
        for pc, target, is_stub in self.branch_patches:
            dest = where(*target) if is_stub else target
            delta = (dest - pc) >> 2
            if not -(1 << 25) <= delta < (1 << 25):
                self.problems.append(('branch-range', hex(pc)))
                continue
            w = struct.unpack_from('<I', self.text, pc)[0]
            struct.pack_into('<I', self.text, pc, (w & 0xFC000000) | (delta & 0x03FFFFFF))

        def set_adrp(pc, page_vm):
            w = struct.unpack_from('<I', self.text, pc)[0]
            imm = ((page_vm & ~0xFFF) - (pc & ~0xFFF)) >> 12
            assert -(1 << 20) <= imm < (1 << 20)
            struct.pack_into('<I', self.text, pc, (w & 0x9F00001F) | ((imm & 3) << 29) | (((imm >> 2) & 0x7FFFF) << 5))

        for (adrps, slots), page_off in zip(merged, ro_slot_pages):
            for apc in adrps:
                set_adrp(apc, dmod_vm + page_off)
            for n, upc in enumerate(slots):
                pc = upc - K
                w = struct.unpack_from('<I', self.text, pc)[0]
                rn, rt = (w >> 5) & 31, w & 31
                struct.pack_into('<I', self.text, pc, 0xF9400000 | ((8 * n // 8) << 10) | (rn << 5) | rt)
        # ---- soft-link paths (_sl_dlopen/dlopen strings) of ported libraries -> their new install names
        for old, new in self.path_map.items():
            if not old.startswith('/') or len(new) > len(old):
                continue
            # every occurrence ending in NUL, including suffixes the linker shares with longer strings
            # (e.g. the path inside "softlink:r:path:/System/Library/...")
            needle = old.encode() + b'\0'
            start = 0
            while True:
                i = self.text.find(needle, start)
                if i < 0:
                    break
                repl = new.encode() + b'\0' * (len(old) - len(new) + 1)
                self.text[i:i + len(repl)] = repl
                self.report['soft-link-paths'] += 1
                start = i + len(needle)
        # ---- relative fields in __TEXT (method lists)
        for off, (kind, val) in self.text_rel.items():
            struct.pack_into('<i', self.text, off, where(kind, val) - off)
        # ---- data segments (rounded to pages, cache layout preserved)
        segs = []
        for s in im.segments:
            if s['name'] in ('__TEXT', '__LINKEDIT') or not s['vs']:
                continue
            lo, hi = floor(s['vm'] - K), ceil(s['vm'] + s['vs'] - K)
            segs.append([lo, hi, s['name'], s])
        # shared-GOT pages at their cache offsets, clustered so few segments are needed
        pages = sorted({floor(a - K) for a in self.got_used})
        clusters = []
        for pg in pages:
            # A segment's fixup chain table counts its pages in 16 bits: keep every cluster well below that.
            if clusters and pg - clusters[-1][1] <= self.got_gap and pg + PAGE - clusters[-1][0] <= 0x8000 * PAGE:
                clusters[-1][1] = pg + PAGE
            else:
                clusters.append([pg, pg + PAGE])
        for lo, hi in clusters:
            segs.append([lo, hi, '__DATA_GOT', None])
        self.report['got-segments'] = len(clusters)
        segs.sort()
        merged = []
        for seg in segs:
            if merged and seg[0] < merged[-1][1]:
                merged[-1][1] = max(merged[-1][1], seg[1])
                merged[-1][2] += '+' + seg[2]
            else:
                merged.append(seg)
        assert not merged or merged[0][0] >= dmod_vm + dmod_size, 'new segments collide with data'
        # ---- assemble fixups at final addresses
        fix = {}
        for off, f in self.fixups.items():
            fix[off] = f
        for off, f in self.dmod_fix.items():
            fix[dmod_vm + off] = f
        for z in self.zero:
            fix.pop(z, None)

        def resolve(f):
            if f[0] == 'bind':
                return ('bind', f[1])
            if f[0] == 'rebase':
                return ('rebase', f[1], f[2])
            return ('rebase', where(f[0], f[1]), 0)
        fix = {k: resolve(v) for k, v in fix.items()}
        # ---- segment table for the output
        out_segs = [dict(name='__TEXT', vm=0, size=ceil(text_end), data=self.text, prot=5, sects=text_sections(im, K, self.lean))]
        out_segs.append(dict(name='__TEXT_MOD', vm=tmod_vm, size=tmod_size,
                             data=self.stubs + b'\0' * (strings_vm - tmod_vm - stubs_size) + self.strings.buf,
                             prot=5, sects=[('__TEXT_MOD', '__stubs', tmod_vm, stubs_size, 0x80000400),
                                            ('__TEXT_MOD', '__cstring', strings_vm, len(self.strings.buf), 2)]))
        # dyld inspects __objc_imageinfo through the raw file mapping at its VM offset, which only
        # equals the file offset in the segments placed right after __TEXT. The new data segment is
        # therefore named __DATA_DIRTY (one of the names libobjc searches) and carries the image
        # info; the image's own __DATA_DIRTY is renamed so the name stays unique.
        dmod_data = bytearray(self.dmod.buf)
        sg_off, sg_size = self.stub_got
        dsects = [('__DATA_DIRTY', '__data', dmod_vm, sg_off, 0),
                  ('__DATA_DIRTY', '__got', dmod_vm + sg_off, sg_size, 0x6),
                  ('__DATA_DIRTY', '__data2', dmod_vm + sg_off + sg_size, selfix_off - sg_off - sg_size, 0),
                  ('__DATA_DIRTY', '__encore_selfix', dmod_vm + selfix_off, 8 * len(self.selfix), 0)]
        if self.imageinfo:
            info = bytearray(self.c.read(self.imageinfo.addr, 8))
            fl = struct.unpack_from('<I', info, 4)[0] & ~((1 << 0) | (1 << 3) | (1 << 7))
            struct.pack_into('<I', info, 4, fl)
            dsects.append(('__DATA_DIRTY', '__objc_imageinfo', dmod_vm + info_off, 8, 0))
            dmod_data[info_off:info_off + 8] = info
        if catlist_off is not None:
            dsects.append(('__DATA_DIRTY', '__objc_catlist', dmod_vm + catlist_off, 8 * len(catlist), 0x10000000))
        dsects.sort(key=lambda x: x[2])
        out_segs.append(dict(name='__DATA_DIRTY', vm=dmod_vm, size=dmod_size, data=dmod_data, prot=3, sects=dsects))
        for lo, hi, name, s in merged:
            buf = bytearray(self.c.read_padded(lo + K, hi - lo))
            # Thread-local descriptors: the iOS 27 cache encodes {thunk, offset<<32 | flags, size<<32}; the
            # iOS 16 dyld expects {thunk, key, offset} (it fills in thunk and key).
            for x in im.sections:
                if (x.flags & 0xFF) == 0x13 and lo <= x.addr - K < hi:
                    for d in range(x.addr - K, x.addr - K + x.size, 24):
                        w1 = struct.unpack_from('<Q', buf, d - lo + 8)[0]
                        struct.pack_into('<QQ', buf, d - lo + 8, 0, w1 >> 32)
                        self.report['tlv-descriptors'] += 1
            if '__DATA_GOT' in name.split('+'):
                # clear every shared-GOT slot this image does not use (other images' entries)
                loc, tgt, _, _ = self.c.pointers(lo + K, hi + K)
                for l in loc.tolist():
                    if l not in self.got_used and not self.im.contains(l):
                        struct.pack_into('<Q', buf, l - K - lo, 0)
            segnames = name.split('+')
            sects = [(x.seg, x.name, x.addr - K, x.size, x.flags) for x in im.sections
                     if x.size and lo <= x.addr - K < hi and x.seg in segnames
                     and x.name not in ('__objc_imageinfo', '__objc_catlist') and looked_up(x.name)]
            outname = next((n for n in segnames if n != '__DATA_GOT'), segnames[0])
            if outname == '__DATA_DIRTY':
                outname = '__DATA_DIRT0'
            sects = [('__DATA_DIRT0' if sg == '__DATA_DIRTY' else sg, sn, a, sz, f) for sg, sn, a, sz, f in sects]
            out_segs.append(dict(name=outname, vm=lo, size=hi - lo, data=buf, prot=3, sects=sects))
        out_segs.sort(key=lambda s: s['vm'])
        # objc image info: clear dyld-optimized bits
        if self.imageinfo:
            for sg in out_segs:
                a = self.imageinfo.addr - K
                if sg['vm'] <= a < sg['vm'] + sg['size']:
                    fl = struct.unpack_from('<I', sg['data'], a - sg['vm'] + 4)[0]
                    struct.pack_into('<I', sg['data'], a - sg['vm'] + 4, fl & ~((1 << 0) | (1 << 3) | (1 << 7)))
        for z in self.zero:
            for sg in out_segs:
                if sg['vm'] <= z < sg['vm'] + sg['size'] and sg['name'] != '__TEXT':
                    struct.pack_into('<Q', sg['data'], z - sg['vm'], 0)
        write_dylib(out, self, out_segs, fix)
        self.report['imports'] = len(self.imports)
        self.report['stubs'] = len(self.stub_for)
        self.report['got-mirror-pages'] = len(self.got_mirror)
        self.report['strings-bytes'] = len(self.strings.buf)
        self.report['data-mod-bytes'] = len(self.dmod.buf)
        return self


# Sections something looks up by name at run time (dyld, libobjc, the Swift runtime, the unwinder,
# TLS, crash reporting). Everything else is reached through pointers, so its header can go.
OBJC_LOOKED_UP = {'__objc_classlist', '__objc_nlclslist', '__objc_catlist', '__objc_catlist2', '__objc_nlcatlist',
                  '__objc_protolist', '__objc_imageinfo', '__objc_selrefs', '__objc_protorefs', '__objc_classrefs',
                  '__objc_superrefs', '__objc_stublist', '__objc_fork_ok', '__objc_msgrefs'}


def looked_up(name):
    return (name.startswith(('__swift5_', '__swift_', '__thread_', '__mod_init', '__mod_term')) or
            name in OBJC_LOOKED_UP or
            name in ('__text', '__init_offsets', '__unwind_info', '__eh_frame', '__crash_info', '__info_plist'))


# Section headers only reflection and debugging tools search for (the runtime reaches their contents through
# relative pointers); lean mode omits them to make room for load commands.
TOOL_ONLY_SECTIONS = ('__swift5_typeref', '__swift5_reflstr', '__swift5_builtin', '__swift5_capture',
                      '__swift5_mpenum', '__swift5_assocty', '__swift_as_entry', '__swift_as_ret',
                      '__swift_as_cont', '__eh_frame')


def text_sections(im, K, lean=False):
    return [(s.seg, s.name, s.addr - K, s.size, s.flags) for s in im.sections
            if s.seg == '__TEXT' and s.size and looked_up(s.name) and not (lean and s.name in TOOL_ONLY_SECTIONS)]


def uleb(n):
    o = bytearray()
    while True:
        b = n & 0x7F
        n >>= 7
        o.append(b | 0x80 if n else b)
        if not n:
            return bytes(o)


def build_chained(segs, fix, imports):
    """LC_DYLD_CHAINED_FIXUPS payload; writes chain entries into segment data."""
    seg_starts = []
    by_seg = collections.defaultdict(list)
    for off in sorted(fix):
        for i, sg in enumerate(segs):
            if sg['vm'] <= off < sg['vm'] + sg['size']:
                by_seg[i].append(off)
                break
        else:
            raise ValueError('fixup outside segments: %#x' % off)
    for i, sg in enumerate(segs):
        offs = by_seg.get(i)
        if not offs:
            seg_starts.append(None)
            continue
        npages = (sg['size'] + PAGE - 1) // PAGE
        starts = [0xFFFF] * npages
        pages = collections.defaultdict(list)
        for o in offs:
            pages[(o - sg['vm']) // PAGE].append(o)
        for p, lst in pages.items():
            lst.sort()
            starts[p] = lst[0] - sg['vm'] - p * PAGE
            for j, o in enumerate(lst):
                nxt = (lst[j + 1] - o) // 4 if j + 1 < len(lst) else 0
                assert (lst[j + 1] - o) % 4 == 0 if j + 1 < len(lst) else True
                assert nxt < 4096, 'chain gap too large'
                f = fix[o]
                if f[0] == 'rebase':
                    tgt, hi = f[1], f[2]
                    assert tgt < (1 << 36)
                    v = tgt | (hi << 36) | (nxt << 51)
                else:
                    v = f[1] | (nxt << 51) | (1 << 63)
                    assert f[1] < (1 << 24)
                struct.pack_into('<Q', sg['data'], o - sg['vm'], v)
        seg_starts.append((sg['vm'], starts))
    # header(28) | starts_in_image | imports | symbols
    hdr_size = 28
    sii = bytearray(struct.pack('<I', len(segs) + 1) + b'\0' * 4 * (len(segs) + 1))   # + __LINKEDIT
    for i, st in enumerate(seg_starts):
        if st is None:
            continue
        while len(sii) % 8:
            sii += b'\0'
        struct.pack_into('<I', sii, 4 + 4 * i, len(sii))
        vm, starts = st
        if len(starts) > 0xffff:
            raise SystemExit('segment %s at %#x spans %d pages' % (segs[i].get('name'), vm, len(starts)))
        body = struct.pack('<IHHQIH', 22 + 2 * len(starts), PAGE, CHAINED_PTR_64_OFFSET, vm, 0, len(starts))
        body += struct.pack('<%dH' % len(starts), *starts)
        sii += body
    while len(sii) % 4:
        sii += b'\0'
    syms = bytearray(b'\0')
    imp = bytearray()
    for ordn, name, addend, weak in imports:
        no = len(syms)
        syms += name.encode() + b'\0'
        assert no < (1 << 23)
        imp += struct.pack('<Ii', (ordn & 0xFF) | (int(weak) << 8) | (no << 9), addend)
    starts_off = hdr_size
    imports_off = starts_off + len(sii)
    symbols_off = imports_off + len(imp)
    hdr = struct.pack('<7I', 0, starts_off, imports_off, symbols_off, len(imports), IMPORT_ADDEND, 0)
    blob = hdr + sii + imp + syms
    while len(blob) % 8:
        blob += b'\0'
    return blob


def write_dylib(out, R, segs, fix):
    im, K = R.im, R.K
    deps, imports = R.deps, R.imports
    if R.lean:
        # Weak libraries nothing is imported from only cost header room; drop them and renumber the ordinals.
        used = {entry[0] for entry in imports}
        kept = [(n, dep) for n, dep in enumerate(deps, 1) if n in used or dep[0] != 'weak']
        renumber = {old_ordinal: new for new, (old_ordinal, _) in enumerate(kept, 1)}
        deps = [dep for _, dep in kept]
        imports = [(renumber.get(entry[0], entry[0]),) + tuple(entry[1:]) for entry in imports]
    chained = build_chained(segs, fix, imports)
    le = im.parse()
    trie = b''
    if im.exports_trie and im.exports_trie[1]:
        lseg = next(s for s in im.segments if s['name'] == '__LINKEDIT')
        trie = R.c.read(lseg['vm'] + im.exports_trie[0] - lseg['fo'], im.exports_trie[1])
    top = max(s['vm'] + s['size'] for s in segs)
    # file layout
    fo = 0
    for s in segs:
        s['fo'] = fo
        fo += ceil(len(s['data']) if s['name'] != '__TEXT' else s['size'])
        s['fs'] = ceil(len(s['data'])) if s['name'] != '__TEXT' else s['size']
    linkedit_fo = fo
    ledata = bytearray(chained)
    chained_off = linkedit_fo
    trie_off = linkedit_fo + len(ledata)
    ledata += trie
    while len(ledata) % 8:
        ledata += b'\0'
    strtab_off = linkedit_fo + len(ledata)
    ledata += b'\0\0\0\0'
    le_vm = ceil(top)
    # load commands
    cmds = []
    for s in segs:
        sects = s['sects']
        lc = struct.pack('<II16sQQQQiiII', 0x19, 72 + 80 * len(sects), s['name'].encode(), s['vm'], s['size'],
                         s['fo'], s['fs'], 7 if s['prot'] != 5 else 5, s['prot'], len(sects), 0)
        for seg, name, addr, size, flags in sects:
            # zero-fill content is present (as zeros) in the relinked file, so describe it as regular
            stype = flags & 0xFF
            if stype in (0x1, 0xC):
                flags = (flags & ~0xFF) | 0x0
            elif stype == 0x12:
                flags = (flags & ~0xFF) | 0x11
            lc += struct.pack('<16s16sQQIIIIIIII', name.encode()[:16], seg.encode()[:16] if seg != s['name'] or True else b'',
                              addr, size, s['fo'] + (addr - s['vm']), 0, 0, 0, flags, 0, 0, 0)
        cmds.append(lc)
    cmds.append(struct.pack('<II16sQQQQiiII', 0x19, 72, b'__LINKEDIT', le_vm, ceil(len(ledata)), linkedit_fo,
                            len(ledata), 1, 1, 0, 0))

    def dylib_cmd(cmd, path):
        p = path.encode() + b'\0'
        size = (24 + len(p) + 7) & ~7
        return struct.pack('<IIIIII', cmd, size, 24, 2, 0x10000, 0x10000) + p + b'\0' * (size - 24 - len(p))
    cmds.append(dylib_cmd(0xD, R.install_name))
    kinds = {'load': 0xC, 'weak': 0x80000018, 'reexport': 0x8000001F, 'upward': 0x80000023, 'lazy': 0x20}
    for kind, path, orig in deps:
        cmds.append(dylib_cmd(kinds[kind], path))
    cmds.append(struct.pack('<IIII', 0x80000034, 16, chained_off, len(chained)))
    if trie:
        cmds.append(struct.pack('<IIII', 0x80000033, 16, trie_off, len(trie)))
    if not R.lean:
        cmds.append(struct.pack('<IIIIII', 0x2, 24, strtab_off, 0, strtab_off, 4))
        cmds.append(struct.pack('<II', 0xB, 80) + b'\0' * 72)
    cmds.append(struct.pack('<II', 0x1B, 24) + uuid.uuid4().bytes)
    cmds.append(struct.pack('<IIIIII', 0x32, 24, 2, 0x100000, 0x1B0000, 0))
    lcs = b''.join(cmds)
    room = min(x[2] for x in segs[0]['sects']) - 32 if segs[0]['sects'] else 0
    if len(lcs) + 64 > room:
        raise HeaderRoom('load commands (%d bytes) do not fit in %d bytes of header room' % (len(lcs), room))
    flags = (im.flags & ~0x80000000) | 0x100000   # clear MH_DYLIB_IN_CACHE; MH_NO_REEXPORTED_DYLIBS off
    flags &= ~0x100000
    hdr = struct.pack('<IiIIIIII', 0xFEEDFACF, 0x0100000C, 0, 6, len(cmds), len(lcs), flags, 0)
    text = segs[0]['data']
    text[:32 + len(lcs)] = hdr + lcs
    with open(out, 'wb') as f:
        for s in segs:
            f.seek(s['fo'])
            if s['name'] == '__TEXT':
                f.write(bytes(s['data'][:s['size']]).ljust(s['size'], b'\0'))
            else:
                f.write(bytes(s['data']))
        f.seek(linkedit_fo)
        f.write(ledata)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('image')
    ap.add_argument('out')
    ap.add_argument('--id', required=True)
    ap.add_argument('--map', action='append', default=[])
    ap.add_argument('--cache', default=dsc.IOS27)
    a = ap.parse_args()
    pm = dict(m.split('=', 1) for m in a.map)
    c = dsc.Cache(a.cache)
    R = Relinker(c, a.image, a.id, pm).run().emit(a.out)
    print(json.dumps(dict(R.report), indent=1))
    probs = collections.Counter(p[0] for p in R.problems)
    print('problems:', dict(probs))
    with open(a.out + '.problems.json', 'w') as f:
        json.dump(R.problems, f, indent=0)


if __name__ == '__main__':
    main()

"""Minimal Mach-O reader for objc metadata in extracted (cache) images.

Reads: sections, selector references, class/method lists (own methods incl.
categories), so we can compare what SwiftUI sends with what UIKitCore 16
implements. Handles dyld-cache extracted arm64/arm64e images where pointers
are chained-fixup/rebase values (low 36 bits = vmaddr, auth/bind bits above).
"""
import struct


class Macho:
    def __init__(self, path):
        self.path = path
        with open(path, 'rb') as f:
            self.data = f.read()
        d = self.data
        magic, = struct.unpack_from('<I', d, 0)
        assert magic == 0xFEEDFACF, hex(magic)
        ncmds, = struct.unpack_from('<I', d, 16)
        off = 32
        self.segs = []
        self.sects = {}
        for _ in range(ncmds):
            cmd, size = struct.unpack_from('<II', d, off)
            if cmd == 0x19:
                segname = d[off + 8:off + 24].split(b'\0')[0].decode()
                vmaddr, vmsize, fileoff, filesize = struct.unpack_from('<QQQQ', d, off + 24)
                nsects, = struct.unpack_from('<I', d, off + 64)
                self.segs.append((segname, vmaddr, vmsize, fileoff, filesize))
                so = off + 72
                for _ in range(nsects):
                    sn = d[so:so + 16].split(b'\0')[0].decode()
                    sg = d[so + 16:so + 32].split(b'\0')[0].decode()
                    addr, ssize, soff = struct.unpack_from('<QQI', d, so + 32)
                    self.sects[(sg, sn)] = (addr, ssize, soff)
                    self.sects.setdefault(('*', sn), (addr, ssize, soff))
                    so += 80
            off += size

    def v2o(self, va):
        for _, vmaddr, vmsize, fileoff, filesize in self.segs:
            if vmaddr <= va < vmaddr + vmsize:
                return fileoff + (va - vmaddr)
        return None

    def ptr(self, va):
        o = self.v2o(va)
        if o is None:
            return None
        v, = struct.unpack_from('<Q', self.data, o)
        return v & 0xFFFFFFFFF  # low 36 bits

    def cstr(self, va):
        o = self.v2o(va)
        if o is None:
            return None
        e = self.data.index(b'\0', o)
        return self.data[o:e].decode('utf8', 'replace')

    def section_bytes(self, name):
        addr, size, off = self.sects[('*', name)]
        return self.data[off:off + size]

    def selrefs(self):
        """Selector names referenced by this image (objc_selrefs)."""
        addr, size, off = self.sects[('*', '__objc_selrefs')]
        out = []
        for i in range(size // 8):
            v, = struct.unpack_from('<Q', self.data, off + i * 8)
            s = self.cstr(v & 0xFFFFFFFFF)
            if s:
                out.append(s)
        return out

    def methnames(self):
        b = self.section_bytes('__objc_methname')
        return [s.decode('utf8', 'replace') for s in b.split(b'\0') if s]

    def stub_selectors(self):
        """Selectors used via objc_msgSend stubs: stub symbol names objc_msgSend$sel. Taken from nm instead."""
        return []

    # ---------------- class / method lists -----------------
    def read_u32(self, va):
        o = self.v2o(va)
        return struct.unpack_from('<I', self.data, o)[0]

    def read_methlist(self, va):
        """Return list of (selector, types) for a method list (relative or absolute)."""
        va &= 0xFFFFFFFFF
        if not va:
            return []
        o = self.v2o(va)
        if o is None:
            return []
        entsize_flags, count = struct.unpack_from('<II', self.data, o)
        entsize = entsize_flags & 0xFFFC
        small = bool(entsize_flags & 0x80000000)
        res = []
        base = o + 8
        for i in range(count):
            eo = base + i * entsize
            if small:
                nameoff, typesoff, impoff = struct.unpack_from('<iii', self.data, eo)
                # name is an offset to a selref (pointer to string)
                selref_va = va + 8 + i * entsize + nameoff
                nm = self.ptr(selref_va)
                name = self.cstr(nm) if nm else None
                tva = va + 8 + i * entsize + 4 + typesoff
                types = self.cstr(tva)
            else:
                n, t, _imp = struct.unpack_from('<QQQ', self.data, eo)
                name = self.cstr(n & 0xFFFFFFFFF)
                types = self.cstr(t & 0xFFFFFFFFF)
            res.append((name, types))
        return res

    def classes(self):
        """Yield (name, superclass_name, inst_methods, class_methods, ivars_count) for classes in __objc_classlist."""
        addr, size, off = self.sects[('*', '__objc_classlist')]
        for i in range(size // 8):
            v, = struct.unpack_from('<Q', self.data, off + i * 8)
            cva = v & 0xFFFFFFFFF
            yield self._class(cva)

    def _class(self, cva):
        isa, sup, _c, _v, bits = struct.unpack_from('<QQQQQ', self.data, self.v2o(cva))
        ro = bits & 0xFFFFFFFFF & ~7
        # class_ro_t: flags u32, instStart u32, instSize u32, reserved u32, ivarLayout ptr, name ptr, baseMethods ptr, baseProtocols, ivars, ...
        roo = self.v2o(ro)
        flags, = struct.unpack_from('<I', self.data, roo)
        name_p, meth_p, proto_p, ivars_p = struct.unpack_from('<QQQQ', self.data, roo + 24)
        name = self.cstr(name_p & 0xFFFFFFFFF)
        inst = self.read_methlist(meth_p)
        # metaclass
        meta_va = isa & 0xFFFFFFFFF
        cls_methods = []
        if meta_va and self.v2o(meta_va):
            mbits, = struct.unpack_from('<Q', self.data, self.v2o(meta_va) + 32)
            mro = mbits & 0xFFFFFFFFF & ~7
            mroo = self.v2o(mro)
            if mroo:
                mm, = struct.unpack_from('<Q', self.data, mroo + 32)
                cls_methods = self.read_methlist(mm)
        sup_name = None
        s = sup & 0xFFFFFFFFF
        if s and self.v2o(s):
            try:
                sbits, = struct.unpack_from('<Q', self.data, self.v2o(s) + 32)
                sro = sbits & 0xFFFFFFFFF & ~7
                sn, = struct.unpack_from('<Q', self.data, self.v2o(sro) + 24)
                sup_name = self.cstr(sn & 0xFFFFFFFFF)
            except Exception:
                pass
        return name, sup_name, inst, cls_methods

    def categories(self):
        """Yield (class_name or None, cat_name, inst_methods, class_methods)."""
        if ('*', '__objc_catlist') not in self.sects:
            return
        addr, size, off = self.sects[('*', '__objc_catlist')]
        for i in range(size // 8):
            v, = struct.unpack_from('<Q', self.data, off + i * 8)
            cva = v & 0xFFFFFFFFF
            co = self.v2o(cva)
            namep, clsp, inst_p, cls_p = struct.unpack_from('<QQQQ', self.data, co)
            catname = self.cstr(namep & 0xFFFFFFFFF)
            clsname = None
            c = clsp & 0xFFFFFFFFF
            if c and self.v2o(c):
                try:
                    bits, = struct.unpack_from('<Q', self.data, self.v2o(c) + 32)
                    ro = bits & 0xFFFFFFFFF & ~7
                    nm, = struct.unpack_from('<Q', self.data, self.v2o(ro) + 24)
                    clsname = self.cstr(nm & 0xFFFFFFFFF)
                except Exception:
                    pass
            yield clsname, catname, self.read_methlist(inst_p), self.read_methlist(cls_p)


def _uleb(d, o):
    r = s = 0
    while True:
        b = d[o]
        o += 1
        r |= (b & 0x7F) << s
        s += 7
        if not b & 0x80:
            return r, o


def exports(path):
    """Export trie of a Mach-O -> {name: address}. Re-exports and stub-and-resolver entries get address from first uleb."""
    m = Macho(path)
    d = m.data
    ncmds, = struct.unpack_from('<I', d, 16)
    off = 32
    tr = None
    for _ in range(ncmds):
        cmd, size = struct.unpack_from('<II', d, off)
        if cmd in (0x80000033, 0x22):  # EXPORTS_TRIE / DYLD_INFO_ONLY
            if cmd == 0x80000033:
                tr = struct.unpack_from('<II', d, off + 8)
            else:
                tr = struct.unpack_from('<II', d, off + 8 + 32)
        off += size
    if tr is None:
        return {}
    base, size = tr
    text_va = m.segs[0][1]
    out = {}
    stack = [(0, '')]
    seen = set()
    while stack:
        node, prefix = stack.pop()
        if (node, prefix) in seen:
            continue
        seen.add((node, prefix))
        o = base + node
        tlen, o = _uleb(d, o)
        if tlen:
            flags, p = _uleb(d, o)
            if flags & 8:  # reexport
                pass
            else:
                addr, p = _uleb(d, p)
                out[prefix] = text_va + addr
        o += tlen
        nchild = d[o]
        o += 1
        for _ in range(nchild):
            e = d.index(b'\0', o)
            label = d[o:e].decode('utf8', 'replace')
            o = e + 1
            child, o = _uleb(d, o)
            stack.append((child, prefix + label))
    return out

"""Find instructions in a cache image that reach outside the image: direct branches
(B/BL) and ADRP-based address computations (ADRP + ADD / LDR / STR on the same base)."""
import numpy as np

S_ATTR_SOME_INSTRUCTIONS = 0x400
S_ATTR_PURE_INSTRUCTIONS = 0x80000000


def code_sections(im):
    return [s for s in im.parse().sections
            if s.seg == '__TEXT' and (s.flags & (S_ATTR_PURE_INSTRUCTIONS | S_ATTR_SOME_INSTRUCTIONS)) and s.size]


def sext(v, bits):
    v = v.astype(np.int64)
    return np.where(v & (1 << (bits - 1)), v - (1 << bits), v)


def branches(cache, sect):
    """(pc, target, is_bl) of every B/BL in the section."""
    w = np.frombuffer(cache.read(sect.addr, sect.size & ~3), dtype='<u4')
    pc = sect.addr + 4 * np.arange(w.size, dtype=np.int64)
    op = w & np.uint32(0xFC000000)
    m = (op == 0x14000000) | (op == 0x94000000)
    tgt = pc[m] + 4 * sext(w[m] & np.uint32(0x03FFFFFF), 26)
    return pc[m], tgt, op[m] == 0x94000000


def writes_reg(u, rd):
    """Conservatively: does instruction u write general register rd?"""
    if (u & 0x0A000000) == 0x08000000:          # loads and stores
        is_load = (u >> 22) & 1
        if (u & 0x3B000000) == 0x39000000:          # unsigned-offset form: opc bits 22-23
            is_load = ((u >> 22) & 3) != 0
        if not is_load:
            return False
        if (u & 0x3A000000) == 0x28000000 and ((u >> 10) & 31) == rd:   # load pair: Rt2
            return True
        return (u & 31) == rd
    if (u & 0xFC000000) in (0x14000000,):           # B
        return False
    if (u & 0xFC000000) == 0x94000000:              # BL clobbers caller-saved registers
        return rd <= 18 or rd == 30
    if (u & 0xFE000000) == 0xD6000000:              # BR/BLR/RET
        return True
    if (u & 0xFF000000) in (0x54000000,) or (u & 0x7E000000) in (0x34000000, 0x36000000):
        return False                                # B.cond / CBZ / TBZ
    if (u & 0xFFC00000) == 0xD5000000:              # system
        return False
    return (u & 31) == rd


def adrp_addresses(cache, sect, window=96, saved_window=6000):
    """Every 64-bit LDR/ADD address formed from an ADRP page, following the register past branches.

    Over-approximates on purpose: it only discovers shared-GOT slots the image may load from, so an extra
    candidate costs one unused fixup while a missed one leaves a NULL class or function pointer. A page kept
    in a callee-saved register is used by blocks far from the ADRP, in code order after branches and epilogues,
    so those scan up to the next function prologue (PACIBSP)."""
    w = np.frombuffer(cache.read(sect.addr, sect.size & ~3), dtype='<u4')
    n = w.size
    is_adrp = (w & np.uint32(0x9F000000)) == 0x90000000
    wl = w.tolist()
    out = []
    for i in np.nonzero(is_adrp)[0].tolist():
        ins = wl[i]
        rd = ins & 31
        imm = ((ins >> 29) & 3) | (((ins >> 5) & 0x7FFFF) << 2)
        if imm & (1 << 20):
            imm -= 1 << 21
        page = ((sect.addr + 4 * i) & ~0xFFF) + (imm << 12)
        saved = 19 <= rd <= 28
        for k in range(i + 1, min(n, i + 1 + (saved_window if saved else window))):
            u = wl[k]
            if saved and u == 0xD503237F:
                break
            if (u >> 5) & 31 == rd:
                if (u & 0xFFC00000) == 0xF9400000:        # LDR Xt, [Xd, #imm]
                    out.append(page + (((u >> 10) & 0xFFF) << 3))
                elif (u & 0xFFC00000) == 0x91000000:      # ADD Xt, Xd, #imm12
                    out.append(page + ((u >> 10) & 0xFFF))
            if not saved and writes_reg(u, rd):
                break
    return out


def page_uses(wl, pcs, i, rd, page):
    """Every ADD / LDR / STR that can see the page an ADRP at index i left in rd, following control flow.

    A function loads a selector page once and uses it in blocks reached by any branch, so a straight-line scan
    misses uses, and each miss passes the runtime a selector that is not one."""
    n = len(wl)
    users, seen, work = {}, set(), [i + 1]
    while work:
        k = work.pop()
        while 0 <= k < n and k not in seen:
            seen.add(k)
            u = wl[k]
            if (u & 0xFC000000) == 0x14000000:                   # B: a block of this function, or a tail call
                t = k + ((u & 0x03FFFFFF) ^ 0x02000000) - 0x02000000
                if 0 <= t < n and abs(t - k) < 0x10000 and wl[t] != 0xD503237F:
                    work.append(t)
                break
            if (u & 0xFF000010) == 0x54000000 or (u & 0x7E000000) == 0x34000000:    # B.cond, CBZ, CBNZ
                work.append(k + (((u >> 5) & 0x7FFFF) ^ 0x40000) - 0x40000)
                k += 1
                continue
            if (u & 0x7E000000) == 0x36000000:                   # TBZ, TBNZ
                work.append(k + (((u >> 5) & 0x3FFF) ^ 0x2000) - 0x2000)
                k += 1
                continue
            if (u & 0xFE000000) == 0xD6000000:
                kind = (u >> 21) & 0xF
                if kind == 2:                                    # RET
                    break
                if kind in (1, 9) and not 19 <= rd <= 28:        # BLR clobbers caller-saved registers
                    break
                k += 1      # BR: a jump table's cases follow it
                continue
            if (u & 0xFFE0001F) == 0xD4200000:                   # BRK
                break
            if (u & 0xFFC00000) == 0x91000000 and ((u >> 5) & 31) == rd:      # ADD Xd, Xn, #imm12
                users[k] = (int(pcs[k]), 'add', page + ((u >> 10) & 0xFFF), u)
                if (u & 31) == rd:
                    break
                k += 1
                continue
            if (u & 0x3B000000) == 0x39000000 and ((u >> 5) & 31) == rd:      # LDR/STR unsigned offset
                size = u >> 30
                vbit = (u >> 26) & 1
                opc = (u >> 22) & 3
                scale = size if not (vbit and opc >= 2) else 4
                kind = 'str' if opc == 0 else 'ldr'
                users[k] = (int(pcs[k]), kind, page + (((u >> 10) & 0xFFF) << scale), u)
                if kind == 'ldr' and (u & 31) == rd and not vbit:
                    break
                k += 1
                continue
            if writes_reg(u, rd):
                break
            k += 1
    return [users[k] for k in sorted(users)]


def adrp_users(cache, sect, window=24, *, selector_page=None):
    """[(adrp_pc, reg, page, [(user_pc, kind, target, word)])]  kind: 'add' | 'ldr' | 'str'."""
    w = np.frombuffer(cache.read(sect.addr, sect.size & ~3), dtype='<u4')
    n = w.size
    pcs = sect.addr + 4 * np.arange(n, dtype=np.int64)
    is_adrp = (w & np.uint32(0x9F000000)) == 0x90000000
    idx = np.nonzero(is_adrp)[0]
    out = []
    wl = w.tolist()
    for i in idx.tolist():
        ins = wl[i]
        rd = ins & 31
        imm = ((ins >> 29) & 3) | (((ins >> 5) & 0x7FFFF) << 2)
        if imm & (1 << 20):
            imm -= 1 << 21
        page = (int(pcs[i]) & ~0xFFF) + (imm << 12)
        # Once a selector page is relocated, every ADD that can see it must also become a selector load.
        if selector_page and selector_page(page):
            out.append((int(pcs[i]), rd, page, page_uses(wl, pcs, i, rd, page)))
            continue
        users = []
        limit = min(n, i + 1 + window)
        for k in range(i + 1, limit):
            u = wl[k]
            if (u & 0xFFC00000) == 0x91000000 and ((u >> 5) & 31) == rd:      # ADD Xd, Xn, #imm12
                users.append((int(pcs[k]), 'add', page + ((u >> 10) & 0xFFF), u))
                if (u & 31) == rd:
                    break
                continue
            if (u & 0x3B000000) == 0x39000000 and ((u >> 5) & 31) == rd:      # LDR/STR unsigned offset
                size = u >> 30
                vbit = (u >> 26) & 1
                opc = (u >> 22) & 3
                scale = size if not (vbit and opc >= 2) else 4
                kind = 'str' if opc == 0 else 'ldr'
                users.append((int(pcs[k]), kind, page + (((u >> 10) & 0xFFF) << scale), u))
                if kind == 'ldr' and (u & 31) == rd and not vbit:
                    break
                continue
            if writes_reg(u, rd):
                break
            if (u & 0xFC000000) == 0x14000000:
                break
        out.append((int(pcs[i]), rd, page, users))
    return out

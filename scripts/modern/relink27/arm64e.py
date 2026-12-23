"""Rewrite arm64e instructions an A11 (no pointer authentication) cannot run into plain arm64 ones."""
import numpy as np

NOP = 0xD503201F
RET = 0xD65F03C0


def u32(a):
    return np.uint32(a)


def rewrite_words(w, stats):
    """w: np.uint32 view (writable). Returns number of words changed."""
    changed = 0

    def apply(name, sel, new):
        nonlocal changed
        n = int(np.count_nonzero(sel))
        if n:
            w[sel] = new[sel] if isinstance(new, np.ndarray) else u32(new)
            stats[name] = stats.get(name, 0) + n
            changed += n

    rn = w & u32(0x3E0)
    apply("PACxx/AUTxx->NOP", (w & u32(0xFFFFC000)) == u32(0xDAC10000), NOP)
    apply("XPACI/D->NOP", (w & u32(0xFFFFFBE0)) == u32(0xDAC143E0), NOP)
    apply("RETAx->RET", (w & u32(0xFFFFFBFF)) == u32(0xD65F0BFF), RET)
    apply("BRAxZ->BR", (w & u32(0xFFFFF81F)) == u32(0xD61F081F), u32(0xD61F0000) | rn)
    apply("BLRAxZ->BLR", (w & u32(0xFFFFF81F)) == u32(0xD63F081F), u32(0xD63F0000) | rn)
    apply("BRAx->BR", (w & u32(0xFFFFF800)) == u32(0xD71F0800), u32(0xD61F0000) | rn)
    apply("BLRAx->BLR", (w & u32(0xFFFFF800)) == u32(0xD73F0800), u32(0xD63F0000) | rn)
    apply("LDAPR->LDAR", (w & u32(0x3FFFFC00)) == u32(0x38BFC000),
          (w & u32(0xC00003FF)) | u32(0x08DFFC00))
    apply("PACGA->MOV #0", (w & u32(0xFFE0FC00)) == u32(0x9AC03000),
          u32(0xAA1F03E0) | (w & u32(0x1F)))

    # LDRAA / LDRAB
    sel = np.nonzero((w & u32(0xFF200400)) == u32(0xF8200400))[0]
    for i in sel:
        x = int(w[i])
        imm = ((x >> 22) & 1) << 9 | ((x >> 12) & 0x1FF)
        if imm & 0x200:
            imm -= 0x400
        off = imm * 8
        wb = (x >> 11) & 1
        rt_rn = x & 0x3FF
        new = None
        if not wb and 0 <= off <= 32760:
            new = 0xF9400000 | ((off >> 3) << 10) | rt_rn
        elif not wb and -256 <= off < 0:
            new = 0xF8400000 | ((off & 0x1FF) << 12) | rt_rn
        elif wb and -256 <= off <= 255:
            new = 0xF8400C00 | ((off & 0x1FF) << 12) | rt_rn
        if new is None:
            stats["LDRAx UNHANDLED"] = stats.get("LDRAx UNHANDLED", 0) + 1
        else:
            w[i] = new
            stats["LDRAx->LDR"] = stats.get("LDRAx->LDR", 0) + 1
            changed += 1
    return changed

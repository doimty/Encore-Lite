#!/usr/bin/env python3
"""Count instructions in an iOS 27 arm64e dump that an A11 (ARMv8.2-A, no PAC, no v8.3+) cannot execute natively.
usage: isa_scan.py <macho> [...]
Scans every code section (S_ATTR_*_INSTRUCTIONS, stubs skipped) as 32-bit words; encodings per the Arm ARM.
  FJCVTZS (v8.3 JSCVT)  mask 0xfffffc00 == 0x1e7e0000
  LDAPR{,B,H} (v8.3 RCpc)  mask 0x3ffffc00 == 0x38bfc000
  LDAPUR*/STLUR* (v8.4 RCpc imm)  mask 0x3f600c00 == 0x19000000 (size in 31:30, opc 1:0 of bits 23:22)
  FCMLA/FCADD (v8.3 CompNum), SDOT/UDOT (v8.2 DotProd, optional), CFINV 0xd500401f, RMIF/SETF8/16 (v8.4 FlagM)
  FRINT32/64{Z,X} (v8.5), BF16 (v8.6)
  PAC: pacibsp/paciasp/autibsp/autiasp, retab/retaa, braa*/blraa*, pacia/autia reg forms (informational:
       an arm64e->arm64 relinker must strip or NOP them; they are HINT-space for the sp forms and run as NOP)
"""
import struct, subprocess, sys, collections

def sections(path):
    out = subprocess.run(['otool', '-l', path], capture_output=True, text=True).stdout
    secs, cur = [], {}
    for l in out.splitlines():
        l = l.strip()
        if l.startswith('sectname'):
            cur = {'name': l.split()[1]}
        elif l.startswith('size') and 'name' in cur and 'size' not in cur:
            cur['size'] = int(l.split()[1], 16)
        elif l.startswith('offset') and 'name' in cur and 'off' not in cur:
            cur['off'] = int(l.split()[1])
        elif l.startswith('flags') and 'name' in cur:
            cur['flags'] = int(l.split()[1], 16)
            secs.append(cur); cur = {}
    return secs

def classify(w):
    if w & 0xfffffc00 == 0x1e7e0000: return 'FJCVTZS (v8.3)'
    if w & 0x3ffffc00 == 0x38bfc000: return 'LDAPR/B/H (v8.3 RCpc)'
    if w & 0x3f200c00 == 0x19000000 and (w >> 22) & 3 in (1, 2, 3, 0) and w & 0x3f000000 == 0x19000000 and w & 0x00200c00 == 0:
        return 'LDAPUR/STLUR (v8.4 RCpc imm)'
    if w & 0xbf20e400 == 0x2e00c400: return 'FCMLA (v8.3)'
    if w & 0xbf20ec00 == 0x2e00e400: return 'FCADD (v8.3)'
    if w & 0xbf20fc00 in (0x0e009400, 0x2e009400): return 'SDOT/UDOT (v8.2 dotprod)'
    if w == 0xd500401f: return 'CFINV (v8.4)'
    if w & 0xffe0001f == 0xba000400 or w & 0xff00001f == 0xba000400: pass
    if w & 0x7fe0fc1f in (0x3a00080d, 0x3a00480d): return 'SETF8/16 (v8.4)'
    if w & 0xff0003f0 == 0xba000400 and w & 0x10 == 0: return 'RMIF (v8.4)'
    if w & 0xffbfe000 in (0x1e28c000, 0x1e29c000): return 'FRINT32/64 (v8.5)'
    if w in (0xd503237f, 0xd503233f, 0xd50323ff, 0xd50323bf): return 'PAC sp-forms (NOP-compatible hints)'
    if w in (0xd65f0fff, 0xd65f0bff): return 'retab/retaa (SIGILL on A11 unless rewritten to ret)'
    if w & 0xfffff800 in (0xd71f0800, 0xd63f0800, 0xd61f0800): return 'braa/blraa/braaz family'
    if w & 0xfffffc00 in (0xdac10000, 0xdac11000, 0xdac11400): return 'pac*/aut* (reg forms, NOP-able hints for x17/x16)'
    return None

def scan(path):
    data = open(path, 'rb').read()
    cnt = collections.Counter(); total = 0
    for s in sections(path):
        if s.get('flags', 0) & 0x80000400 == 0: continue
        if s['name'] in ('__stubs', '__stub_helper', '__auth_stubs', '__objc_stubs') or s.get('off', 0) == 0: continue
        n = s['size'] // 4
        total += n
        for w in struct.unpack_from('<%dI' % n, data, s['off']):
            k = classify(w)
            if k: cnt[k] += 1
    return total, cnt

if __name__ == '__main__':
    for p in sys.argv[1:]:
        total, cnt = scan(p)
        print('%s: %d instruction words in code sections' % (p, total))
        for k, v in sorted(cnt.items()):
            print('   %-60s %d' % (k, v))

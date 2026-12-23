"""Regression tests for shared-cache selector address reuse."""
import struct
from types import SimpleNamespace
import unittest

import codescan


class SelectorUsers(unittest.TestCase):
    def scan(self, middle, selector=True):
        # ADRP x28, page; ADD x1, x28, #0xf18; ...; ADD x1, x28, #0xf18
        words = [0x9000001c, 0x913c6381, *middle, 0x913c6381]
        data = struct.pack(f'<{len(words)}I', *words)
        cache = SimpleNamespace(read=lambda a, n: data[a:a+n])
        sect = SimpleNamespace(addr=0, size=len(data))
        return codescan.adrp_users(cache, sect, selector_page=lambda page: selector)[0][3]

    def test_callee_saved_selector_across_calls(self):
        middle = [0x94000001] * 62
        self.assertEqual([(pc, target) for pc, _, target, _ in self.scan(middle)],
                         [(4, 0xf18), (256, 0xf18)])
        self.assertEqual(len(self.scan(middle, selector=False)), 1)

    def test_stop_on_overwrite_or_transfer(self):
        for instruction in (0xaa0003fc, 0xd65f03c0, 0x14000002):
            with self.subTest(instruction=hex(instruction)):
                self.assertEqual(len(self.scan([instruction])), 1)

    def test_branches_inside_the_function(self):
        add = 0x913c6381
        ret = 0xd65f03c0
        # B over a gap, CBZ to a block after a RET, and a BLR that keeps the callee-saved page.
        for middle in ([0x14000001], [0xb4000060, add, ret], [0xd63f0100]):
            with self.subTest(middle=[hex(w) for w in middle]):
                self.assertEqual(self.scan(middle)[-1][0], 4 * (2 + len(middle)))


if __name__ == '__main__':
    unittest.main()

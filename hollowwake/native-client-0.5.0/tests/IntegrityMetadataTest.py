"""Owned byte fixtures for the original guard's arithmetic; no game input."""
import struct
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'private-package'))
from integrity_metadata import _fold, _calculate_image


class IntegrityArithmetic(unittest.TestCase):
    def test_reverse_words_and_prefix_bytes(self):
        for length, expected in [(0, 0), (4, 0x04030201), (5, 0x05040303),
                                 (6, 0x06050602), (7, 0x07050705), (8, 0x0C040404)]:
            with self.subTest(length=length):
                self.assertEqual(_fold(bytes(range(1, length+1))), expected)

    def test_real_loader_delta_normalization_preserves_digest(self):
        original = bytearray(range(64))
        struct.pack_into('<Q', original, 20, 0x140000030)
        regions, relocations = [(0, 48), (56, 8)], [20]
        expected = _calculate_image(original, regions, relocations)
        moved = bytearray(original)
        delta = 0x7FF000000000 - 0x140000000
        struct.pack_into('<Q', moved, 20, 0x140000030 + delta)
        self.assertEqual(_calculate_image(moved, regions, relocations, delta), expected)
        self.assertNotEqual(_calculate_image(moved, regions, relocations), expected)

    def test_protected_header_change_requires_updated_metadata(self):
        before = bytes(8)
        after = bytearray(before)
        after[3] = 0x20
        self.assertEqual(_calculate_image(before, [(0, 8)], []) ^
                         _calculate_image(after, [(0, 8)], []), 0x20000000)

    def test_code_corruption_changes_actual_digest(self):
        before = bytearray(range(64))
        struct.pack_into('<Q', before, 20, 0x140000030)
        after = bytearray(before)
        after[5] ^= 1
        self.assertNotEqual(_calculate_image(before, [(0, 64)], [20]),
                            _calculate_image(after, [(0, 64)], [20]))

    def test_pointer_crossing_range_is_rejected(self):
        with self.assertRaisesRegex(ValueError, 'straddles'):
            _calculate_image(bytes(64), [(0, 24)], [20])

    def test_missing_pointer_coverage_is_rejected(self):
        with self.assertRaisesRegex(ValueError, 'coverage'):
            _calculate_image(bytes(64), [(0, 8)], [20])


if __name__ == '__main__':
    unittest.main()

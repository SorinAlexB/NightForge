import unittest

from limits import clamp


class Limits(unittest.TestCase):
    def test_in_range(self):
        self.assertEqual(clamp(4, 0, 9), 4)

    def test_bounds(self):
        self.assertEqual(clamp(12, 0, 9), 9)
        self.assertEqual(clamp(-1, 0, 9), 0)

    def test_invalid(self):
        with self.assertRaises(ValueError):
            clamp(3, 5, 0)

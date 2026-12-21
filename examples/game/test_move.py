import unittest

from move import step


class Movement(unittest.TestCase):
    def test_move(self):
        self.assertEqual(step(4, 1), 5)

    def test_edges(self):
        self.assertEqual(step(9, 1), 9)
        self.assertEqual(step(0, -1), 0)

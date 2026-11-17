import unittest

import numpy as np

from paw_footprints import convex_hull_indices, projection_overlap


class FootprintTests(unittest.TestCase):
    def setUp(self):
        self.square = np.array([[0., 0.], [1., 0.], [1., 1.], [0., 1.]])

    def test_overlap_touch_and_gap_are_distinct(self):
        self.assertAlmostEqual(projection_overlap(self.square, self.square + [.5, 0]), .5)
        self.assertAlmostEqual(projection_overlap(self.square, self.square + [1, 0]), 0)
        self.assertAlmostEqual(projection_overlap(self.square, self.square + [1.1, 0]), -.1)

    def test_duplicate_and_interior_sole_vertices_do_not_change_hull(self):
        cloud = np.concatenate([self.square, [[.5, .5], [0, 0], [.4, 0]]])
        hull = cloud[convex_hull_indices(cloud)]
        self.assertEqual(len(hull), 4)
        self.assertAlmostEqual(projection_overlap(hull, self.square + [.5, 0]), .5)

    def test_common_rotation_preserves_overlap(self):
        a = .71
        rotation = np.array([[np.cos(a), -np.sin(a)], [np.sin(a), np.cos(a)]])
        self.assertAlmostEqual(projection_overlap(self.square @ rotation.T,
                               (self.square + [.5, 0]) @ rotation.T), .5)

    def test_degenerate_contact_does_not_claim_separation(self):
        with self.assertRaises(AssertionError):
            convex_hull_indices(np.array([[0, 0], [1, 0], [2, 0]]))


if __name__ == '__main__':
    unittest.main()

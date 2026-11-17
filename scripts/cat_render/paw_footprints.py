"""Conservative sole convex-hull overlap in the horizontal scene plane."""
import numpy as np


def convex_hull_indices(points):
    points = np.asarray(points)
    order = sorted(range(len(points)), key=lambda i: (points[i, 0], points[i, 1]))
    unique = []
    for index in order:
        if not unique or not np.array_equal(points[index], points[unique[-1]]):
            unique.append(index)
    def cross(i, j, k):
        a, b = points[j] - points[i], points[k] - points[i]
        return a[0] * b[1] - a[1] * b[0]
    lower, upper = [], []
    for index in unique:
        while len(lower) >= 2 and cross(lower[-2], lower[-1], index) <= 0:
            lower.pop()
        lower.append(index)
    for index in reversed(unique):
        while len(upper) >= 2 and cross(upper[-2], upper[-1], index) <= 0:
            upper.pop()
        upper.append(index)
    hull = np.array(lower[:-1] + upper[:-1], dtype=int)
    assert len(hull) >= 3, 'Sole footprint is degenerate; cannot establish polygon separation'
    return hull


def projection_overlap(first, second):
    """Minimum interval overlap over all separating axes; <=0 is disjoint.

    This is a projection statistic, not Euclidean mesh penetration depth.
    Convex hulls may include gaps between toes, so positive overlap needs review.
    """
    edges = np.concatenate([np.roll(polygon, -1, axis=0) - polygon for polygon in [first, second]])
    normals = np.stack((-edges[:, 1], edges[:, 0]), axis=1)
    sizes = np.linalg.norm(normals, axis=1)
    normals = normals[sizes > 1e-12] / sizes[sizes > 1e-12, None]
    a, b = first @ normals.T, second @ normals.T
    overlap = np.minimum(a.max(axis=0), b.max(axis=0)) - np.maximum(a.min(axis=0), b.min(axis=0))
    return float(overlap.min())

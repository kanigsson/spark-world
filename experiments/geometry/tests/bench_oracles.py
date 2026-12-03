"""External construction times on the same xorshift point sequence as Measure."""
from statistics import median
from time import perf_counter

import numpy as np
from scipy.spatial import ConvexHull, Delaunay, cKDTree


def data(n):
    state = 123456789
    coords = []
    for _ in range(2*n):
        state ^= (state << 13) & 0xffffffff
        state ^= state >> 17
        state ^= (state << 5) & 0xffffffff
        coords.append(state % 2**20 - 2**19)
    return np.array(coords, dtype='float64').reshape((-1,2))


def measure(label, n, run):
    times = []
    p = data(n)
    for _ in range(7):
        start = perf_counter()
        count = run(p)
        times.append(perf_counter()-start)
    print(f'{label:22s} n={n:6d}  {median(times)*1000:9.3f} ms  check={count}')


def closest(p):
    ds, _ = cKDTree(p).query(p, k=2)
    return round(ds[:,1].min()**2)


measure('cKDTree construction',4000,lambda p: cKDTree(p).n)
measure('cKDTree closest pair',4000,closest)
measure('Qhull convex hull',32768,lambda p: len(ConvexHull(p).vertices))
measure('Qhull Delaunay',1000,lambda p: len(Delaunay(p).simplices))

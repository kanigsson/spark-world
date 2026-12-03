"""Differential checks against GEOS via Shapely."""
from itertools import product
import random
import subprocess

from shapely.geometry import LineString, Point, Polygon


def segment(a, b):
    return Point(a) if a == b else LineString((a, b))


def main():
    rng = random.Random(164325)
    grid = list(product(range(-1, 2), repeat=2))
    cases = [([(0, 0)] * n, (0, 0)) for n in range(5)]
    for n in range(1, 11):
        for _ in range(150):
            ring = rng.choices(grid, k=n)
            cases.append((ring, rng.choice(grid)))
    data = ''.join(' '.join(map(str, (len(ring), *p, *(v for xy in ring for v in xy))))
                   + '\n' for ring, p in cases)
    lines = subprocess.check_output(['bin/polygon_queries'], input=data, text=True).splitlines()
    for (ring, p), line in zip(cases, lines, strict=True):
        q = Point(p)
        edges = [segment(ring[i-1], b) for i, b in enumerate(ring)]
        boundary = any(edge.intersects(q) for edge in edges)
        inside = len(ring) >= 3 and Polygon(ring).contains(q)
        area = sum(ring[i-1][0]*y-ring[i-1][1]*x for i, (x, y) in enumerate(ring))
        hit = len(ring) >= 4 and edges[1].intersects(edges[3])
        want = (1 if boundary else 2 if inside else 0, area, hit)
        assert tuple(map(int, line.split())) == want, (ring, p, line, want)
    print(f'{len(cases)} GEOS ring and segment cases passed')


if __name__ == '__main__':
    main()

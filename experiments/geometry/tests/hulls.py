"""An independent monotone-chain oracle, with optional GEOS comparison."""
from itertools import product
import random
import subprocess
import sys


def chain(points):
    result = []
    for c in points:
        while len(result) > 1:
            a, b = result[-2:]
            if (b[0]-a[0])*(c[1]-a[1]) > (b[1]-a[1])*(c[0]-a[0]):
                break
            result.pop()
        result.append(c)
    return result


def decode(row):
    n, *coords = map(int, row.split())
    assert len(coords) == 2*n
    return list(zip(coords[::2], coords[1::2]))


def main():
    rng = random.Random(48812)
    grid = list(product(range(3), repeat=2))
    cases = [[p for i, p in enumerate(grid) if mask >> i & 1] for mask in range(512)]
    for _ in range(140):
        pts = [(rng.randint(-2**31, 2**31-1), rng.randint(-2**31, 2**31-1))
               for _ in range(rng.randrange(1, 50))]
        pts += rng.choices(pts, k=8)
        rng.shuffle(pts)
        cases.append(pts)
    data = ''.join(str(len(ps)) + ' ' + ' '.join(str(x) for p in ps for x in p) + '\n'
                   for ps in cases)
    rows = subprocess.check_output(['bin/hull_queries'], input=data, text=True).splitlines()
    for pts, low, high in zip(cases, rows[::2], rows[1::2], strict=True):
        unique = sorted(set(pts))
        assert decode(low) == chain(unique) and decode(high) == chain(reversed(unique))
        if '--geos' in sys.argv:
            from shapely.geometry import MultiPoint
            hull = MultiPoint(pts).convex_hull
            geom = hull.exterior if hull.geom_type == 'Polygon' else hull
            if unique:
                assert set(geom.coords) == set(decode(low) + decode(high))
            else:
                assert hull.is_empty
    print(f'{len(cases)} hulls passed')


if __name__ == '__main__':
    main()

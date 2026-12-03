"""Check coverage, non-overlap, incidence, original indices and Delaunay legality."""
from itertools import product
import random
import subprocess
import sys

from hulls import chain


def cross(a, b, c):
    return (b[0]-a[0])*(c[1]-a[1]) - (b[1]-a[1])*(c[0]-a[0])


def incircle(a, b, c, p):
    # Expand as three lifts times their opposite oriented areas.
    a, b, c = [(q[0]-p[0], q[1]-p[1]) for q in (a,b,c)]
    norm = lambda q: q[0]**2 + q[1]**2
    o = (0, 0)
    return norm(a)*cross(o,b,c) + norm(b)*cross(o,c,a) + norm(c)*cross(o,a,b)


def main():
    grid = list(product(range(3), repeat=2))
    cases = [[p for i,p in enumerate(grid) if mask >> i & 1] for mask in range(512)]
    circle = [(-5,0),(-4,-3),(0,-5),(4,-3),(5,0),(4,3),(0,5),(-4,3)]
    corners = list(product((-2**31,2**31-1), repeat=2))
    cases += [circle, list(reversed(circle)), corners, corners + [(0,0)], circle*2]
    rng = random.Random(6540237)
    # Interleaving repeated sites changes original indices. The grids exercise
    # neighborhood deletion, cocircular fans and multiple output chunks.
    lattice = list(product(range(8), range(7)))
    random.Random(1729).shuffle(lattice)
    cases.extend([lattice, lattice[::5] + lattice + lattice[1::7]])
    for _ in range(80):
        cases.append([(rng.randrange(-100000,100000), rng.randrange(-100000,100000))
                      for _ in range(rng.randint(4,24))])
    data = ''.join(str(len(ps)) + ' ' + ' '.join(str(x) for p in ps for x in p)+'\n'
                   for ps in cases)
    rows = subprocess.check_output(['bin/mesh_queries'], input=data, text=True).splitlines()
    for pts,row in zip(cases,rows,strict=True):
        inds = list(map(int,row.split()))
        faces = list(zip(inds[::3], inds[1::3], inds[2::3], strict=True))
        assert all(pts.index(pts[i]) == i for i in inds)
        unique = sorted(set(pts))
        hull = chain(unique)[:-1] + chain(reversed(unique))[:-1]
        hull_area = sum(cross((0,0), hull[i-1], v) for i,v in enumerate(hull))
        area = 0
        tied = False
        for i,j,k in faces:
            a,b,c = pts[i],pts[j],pts[k]
            signed = cross(a,b,c)
            assert signed > 0 and a == min(a,b,c)
            area += signed
            boundary = [p for p in unique if incircle(a,b,c,p) == 0]
            assert a == min(boundary)
            assert all(incircle(a,b,c,p) <= 0 for p in unique)
            tied |= len(boundary) > 3
        assert area == hull_area
        assert len(faces) == len(set(tuple(sorted(f)) for f in faces))
        if not hull_area:
            assert not faces
            continue
        assert set(pts[i] for i in inds) == set(pts)
        if '--external' in sys.argv:
            from scipy.spatial import Delaunay
            from shapely.geometry import MultiPoint, Polygon
            from shapely.ops import unary_union
            triangles = [Polygon([pts[i] for i in face]) for face in faces]
            polygon = MultiPoint(pts).convex_hull
            assert unary_union(triangles).equals(polygon)
            for i, t in enumerate(triangles):
                assert all(t.intersection(v).area == 0 for v in triangles[:i])
            if not tied:
                oracle = {tuple(sorted(unique[i] for i in tri)) for tri in Delaunay(unique).simplices}
                assert oracle == {tuple(sorted(pts[i] for i in tri)) for tri in faces}
    print(f'{len(cases)} Delaunay meshes passed')


if __name__ == '__main__':
    main()

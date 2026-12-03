"""Compare constructed intersections with rational line equations and GEOS."""
from fractions import Fraction
from itertools import product
import random
import subprocess
import sys

from meshes import cross


def on(q, a, b):
    return cross(a,b,q) == 0 and min(a,b) <= q <= max(a,b)


def solve(a,b,c,d):
    contacts = sorted({p for p in (a,b,c,d) if on(p,a,b) and on(p,c,d)})
    if len(contacts) == 2:
        return ('overlap', *contacts[0], *contacts[-1])
    if contacts:
        return ('point', *contacts[0])
    # Solve the two line equations ax + by = c by Cramer's rule.
    def line(p,q):
        u,v = p[1]-q[1], q[0]-p[0]
        return u,v,u*p[0]+v*p[1]
    u,v,k = line(a,b)
    w,z,m = line(c,d)
    det = u*z-v*w
    if det:
        p = Fraction(k*z-v*m,det), Fraction(u*m-k*w,det)
        if on(p,a,b) and on(p,c,d):
            return ('point',*p)
    return ('none',)


def main():
    grid = list(product(range(3),repeat=2))
    cases = list(product(grid,repeat=4))
    rng = random.Random(4490)
    for _ in range(800):
        cases.append([tuple(rng.randrange(-2**31,2**31) for _ in range(2)) for _ in range(4)])
    data = ''.join(' '.join(str(v) for p in ps for v in p) + '\n' for ps in cases)
    rows = subprocess.check_output(['bin/intersection_queries'],input=data,text=True).splitlines()
    if '--geos' in sys.argv:
        from shapely.geometry import Point, LineString
        def geom(a,b):
            return Point(a) if a == b else LineString([a,b])
    for ps,row in zip(cases,rows,strict=True):
        kind,*values = row.split()
        v = list(map(int,values))
        res = (kind,Fraction(v[0],v[2]),Fraction(v[1],v[2])) if kind == 'point' else (kind,*v)
        assert res == solve(*ps), (ps,res,solve(*ps))
        if '--geos' in sys.argv:
            hit = geom(*ps[:2]).intersection(geom(*ps[2:]))
            assert kind == ('none' if hit.is_empty else 'point' if hit.geom_type == 'Point' else 'overlap')
    print(f'{len(cases)} exact segment constructions passed')


if __name__ == '__main__':
    main()

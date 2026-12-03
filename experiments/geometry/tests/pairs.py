"""Check original indices and exact distance, including shifted Ada bounds."""
import random
import subprocess
import sys

from kernel import distance


def main():
    rng = random.Random(8375842)
    cases = [[(0, 0)] * 5, [(3, 5), (7, 9)], [(0, y) for y in range(65)],
             [(x, x) for x in range(65)], [(x, y) for x in range(8) for y in range(8)]]
    for radius in [3, 100, 2**31-1]:
        for _ in range(120):
            cases.append([(rng.randint(-radius, radius), rng.randint(-radius, radius))
                          for _ in range(rng.randint(2, 80))])
    starts = [2**31-len(p) if i % 2 == 0 else 3 for i, p in enumerate(cases)]
    data = ''.join(f'{len(ps)} {first} ' + ' '.join(str(v) for p in ps for v in p) + '\n'
                   for first, ps in zip(starts, cases))
    rows = subprocess.check_output(['bin/pair_queries'], input=data, text=True).splitlines()
    for pts, first, row in zip(cases, starts, rows, strict=True):
        a, b, c, d = [int(n)-first for n in row.split()]
        assert all(0 <= i < len(pts) for i in (a,b,c,d)) and a != b and c != d
        optimum = min(distance(p, q) for i,p in enumerate(pts) for q in pts[i+1:])
        assert distance(pts[a], pts[b]) == distance(pts[c], pts[d]) == optimum
        if '--scipy' in sys.argv:
            from scipy.spatial import cKDTree
            _, neighbors = cKDTree(pts).query(pts, k=2)
            assert min(distance(p, pts[j]) for p, (_, j) in zip(pts, neighbors)) == optimum
    print(f'{len(cases)} closest pair cases passed')


if __name__ == '__main__':
    main()

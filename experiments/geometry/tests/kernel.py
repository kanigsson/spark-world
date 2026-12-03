"""Use integer Laplace expansion, independent of translated/split products."""
from itertools import product
import random
import subprocess


def det(rows):
    if len(rows) == 1:
        return rows[0][0]
    return sum((-1)**j * v * det([r[:j] + r[j+1:] for r in rows[1:]])
               for j, v in enumerate(rows[0]))


def distance(p, q):
    return sum((a - b)**2 for a, b in zip(p, q))


def sign_index(n):
    return 1 + (n > 0) - (n < 0)


def check():
    rng = random.Random(82361)
    lo, hi = -(2**31), 2**31 - 1
    corners = list(product((lo, hi), repeat=2)) + [(0, 0)]
    cases = list(product(corners, repeat=4))
    for _ in range(1000):
        cases.append([tuple(rng.randint(lo, hi) for _ in range(2)) for _ in range(4)])
    data = ''.join(' '.join(str(n) for p in ps for n in p) + '\n' for ps in cases)
    lines = subprocess.check_output(['bin/kernel_queries'], input=data, text=True).splitlines()
    for points, line in zip(cases, lines, strict=True):
        a, b, c, d = points
        circle = det([[x, y, x*x+y*y, 1] for x, y in points])
        want = (det([[x, y, 1] for x, y in [a, b, c]]), distance(a, b),
                sign_index(distance(a, b) - distance(c, d)),
                sign_index(circle), circle)
        got = tuple(map(int, line.split()))
        assert got == want, (points, want, got)
    print(f'{len(cases)} exact predicate cases passed')


if __name__ == '__main__':
    check()

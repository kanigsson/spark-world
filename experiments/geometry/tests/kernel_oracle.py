"""Compare the integer kernel with independent SymPy matrices."""
import random
import subprocess

from sympy import Matrix


def main():
    rng = random.Random(43298422)
    cases = []
    for _ in range(96):
        ps = [[rng.randrange(-2**31, 2**31) for _ in range(2)] for _ in range(4)]
        cases.append(ps)
    data = ''.join(' '.join(str(x) for p in ps for x in p) + '\n' for ps in cases)
    rows = subprocess.check_output(['bin/kernel_queries'], input=data, text=True).splitlines()
    for ps, row in zip(cases, rows, strict=True):
        area, _, _, _, determinant = map(int, row.split())
        assert area == Matrix([[x, y, 1] for x, y in ps[:3]]).det()
        assert determinant == Matrix([[x, y, x*x+y*y, 1] for x, y in ps]).det()
    print(f'{len(cases)} SymPy determinant comparisons passed')


if __name__ == '__main__':
    main()

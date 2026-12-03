"""Certify the Cox scaling cache emitted by Ada, using exact integer sums."""

from fractions import Fraction
from pathlib import Path
import subprocess
import sys

B = 2**64
EXPONENTS = range(-341, 326)


def floor_sum(count, modulus, slope, offset):
    """Sum floor((slope*i + offset)/modulus) for 0 <= i < count."""
    total = 0
    while True:
        whole, slope = divmod(slope, modulus)
        total += whole * count * (count - 1) // 2
        whole, offset = divmod(offset, modulus)
        total += whole * count
        # Count lattice points by column instead of row. The new modulus
        # is the reduced slope, strictly smaller at every nonterminal step.
        count, offset = divmod(slope * count + offset, modulus)
        if not count:
            return total
        slope, modulus = modulus, slope


def check_row(q, high, correction):
    exact = Fraction(10) ** q
    log = exact.numerator.bit_length() - exact.denominator.bit_length()
    if exact < Fraction(2) ** log:
        log -= 1
    r = exact * Fraction(2) ** (127 - log)
    p = B * high - correction
    assert B // 2 <= high < B and 0 <= correction < B
    assert 2**127 <= r < 2**128 and 0 <= p - r < 1, q

    # For X = step*i and D = 2**(129+shift), the desired code is
    # floor(X*r/D) + ceil(X*r/D). Each bound is checked separately.
    # The formatter's endpoints have nine zero bits. The parser normalizes
    # at most 18 decimal digits (or the adjacent prefix) and shifts by >= 8.
    for step, first_shift in [(512, 0), (16, 8)]:
        count = B // step
        for shift in range(first_shift, 64):
            d = 2 ** (129 + shift)
            m = d * r.denominator
            a = step * r.numerator
            # K = ceil(X*p/B). The model accepts residues 0 and 1 as
            # exact. Its floor can only be high, and its ceil can only be
            # low, since 0 <= X*(p-r) < B. Equality of each sum therefore
            # implies equality for every X in this arithmetic progression.
            assert floor_sum(count, d, step * p, B - 1) == floor_sum(
                count, m, a, 0
            ), (q, step, shift, "floor")
            assert floor_sum(count, d, step * p, d - B - 1) == floor_sum(
                count, m, a, m - 1
            ), (q, step, shift, "ceil")


def main(exe):
    # Cross-check the accelerated sum against its definition on small grids,
    # including zero counts, exact boundaries and offsets above the modulus.
    for count in range(9):
        for modulus in range(1, 10):
            for slope in range(12):
                for offset in range(12):
                    assert floor_sum(count, modulus, slope, offset) == sum(
                        (slope * i + offset) // modulus for i in range(count)
                    )
    rows = subprocess.check_output([exe], text=True).splitlines()
    values = [tuple(map(int, row.split())) for row in rows]
    assert [q for q, _, _ in values] == list(EXPONENTS)
    for q, high, correction in values:
        check_row(q, high, correction)
    print(f"{len(values)} Ada scaling multipliers certified over both operand domains")


if __name__ == "__main__":
    if not __debug__:
        sys.exit("run with Python assertions enabled")
    main(Path(sys.argv[1]).resolve())

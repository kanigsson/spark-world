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


def check_row(q, high, correction, ada_log, yy_floor):
    exact = Fraction(10) ** q
    log = exact.numerator.bit_length() - exact.denominator.bit_length()
    if exact < Fraction(2) ** log:
        log -= 1
    assert ada_log == log, q
    r = exact * Fraction(2) ** (127 - log)
    assert yy_floor <= r < yy_floor + 1, q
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
    powers = [list(map(int, row.split()[1:])) for row in rows if row.startswith("power ")]
    grids = [list(map(int, row.split()[1:])) for row in rows if row.startswith("grid ")]
    assert [row[0] for row in powers] == list(EXPONENTS)
    for row in powers:
        check_row(*row)
    # The common scaling code represents floor(2*x) + ceil(2*x). Check
    # the unit conversion used to compose formatter and parser rounding.
    normalized = {q: Fraction(10)**q * Fraction(2)**(127-log)
                  for q, _, _, log, _ in powers}
    logs = {q: log for q, _, _, log, _ in powers}
    assert [e for e, _, _ in grids] == list(range(-1074, 972))
    for e, regular, skew in grids:
        for asymmetric, q in [(False, regular), (True, skew)]:
            ulp = Fraction(2) ** e * Fraction(10) ** q
            width = ulp * (Fraction(3, 4) if asymmetric else 1)
            # Every open/closed IEEE cell contains a positive integer on
            # this grid. At width exactly one the regular center is an
            # integer, so both endpoints are half-integers.
            # Formatter shift = z-e-log-3. After cancellation the factor
            # 2**z / 2**(129+shift) no longer depends on normalization z.
            assert normalized[q] * Fraction(2)**(e + logs[q] - 126) == 2 * ulp
            assert 1 <= width < 10, (e, q, asymmetric)
            assert width != 1 or (not asymmetric and ulp == 1)
            assert (2**53 - Fraction(1, 2)) * ulp < 10**18
    yy = (list(map(int, row.split()[1:])) for row in rows if row.startswith("yy "))
    for e in range(-1074, 972):
        for irregular in (0, 1):
            ee, ii, k, shift = next(yy)
            assert (ee, ii) == (e, irregular)
            width = Fraction(2) ** e * (Fraction(3, 4) if irregular else 1)
            assert Fraction(10) ** k <= width < Fraction(10) ** (k + 1)
            assert shift == e + logs[-k]
    assert next(yy, None) is None
    prefixes = (list(map(int, row.split()[1:])) for row in rows if row.startswith("prefix "))
    for precision, frac, bias in [(0, 23, 127), (1, 52, 1023)]:
        for q, _, _, log, _ in powers:
            power = Fraction(10) ** q
            for z in range(4, 64):
                pp, qq, zz, field, shift = next(prefixes)
                assert (pp, qq, zz) == (precision, q, z)
                e = frac + bias - field
                assert shift == z - e - log - 3
                unit = power * Fraction(2) ** e
                # Exact extrema over every possible integer prefix with z
                # leading zeros, including the upper adjacent prefix 10**18.
                assert normalized[q] * Fraction(2)**(z - 129 - shift) == 2 * unit
                lower = 2**(63-z) * unit
                upper = min(10**18, 2**(64-z)-1) * unit
                assert 0 < lower <= upper < 4 * 2**frac
                assert field == 1 or lower >= 2**frac
                if shift >= 64:
                    assert field == 1 and upper < Fraction(1, 2)
    assert next(prefixes, None) is None
    print(f"{len(powers)} compiled power/log rows, {2*len(grids)} grid choices per formatter "
          f"and {2*60*len(powers)} binary prefix scales certified")


if __name__ == "__main__":
    if not __debug__:
        sys.exit("run with Python assertions enabled")
    main(Path(sys.argv[1]).resolve())

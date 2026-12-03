"""Audit significant-digit minimality across decimal decades using exact rationals.

Use the host's IEEE decoding and enumerate decimal coefficient intervals by
digit count. This also checks closest selection across two different exponents,
where merely ruling out the next coarser grid would be a weaker test.
"""
import itertools
import re
import struct
from fractions import Fraction
from differential import batch, rng


def value(raw, width):
    code = ">f" if width == 32 else ">d"
    return Fraction.from_float(struct.unpack(code, raw.to_bytes(width // 8, "big"))[0])


def decade(x):
    e = len(str(x.numerator)) - len(str(x.denominator))
    return e - (x < Fraction(10)**e)


def inspect(width, frac, max_exp):
    w = "s" if width == 32 else "d"
    inf = (2 * max_exp + 1) << frac
    # In a binade with ulp 1/4, adjacent one-decimal coefficients
    # can be equally close. Exercise both directions of the even tie.
    quarters = (max_exp + frac - 2) << frac
    patterns = list(range(1, 130)) + [inf - 1, quarters + 1, quarters + 3]
    for field in range(1, 2 * max_exp + 1, 7):
        patterns.extend([(field << frac) + i for i in (-1, 0, 1)])
    patterns.extend(rng.randrange(1, inf) for _ in range(500))
    images = batch("queries", [f"{w}F{b}" for b in patterns])
    for mode in ("C", "Z"):
        assert batch("queries", [f"{w}{mode}{b}" for b in patterns]) == images
    ties = crossings = 0
    for raw, text in zip(patterns, images):
        v = value(raw, width)
        lo = (v + value(raw - 1, width)) / 2
        successor = value(raw + 1, width) if raw < inf - 1 else Fraction(2)**(max_exp + 1)
        hi = (successor + v) / 2
        x = Fraction(text)
        assert lo <= x <= hi and (raw % 2 == 0 or lo < x < hi)
        coeff = text.split("e")[0].replace(".", "")
        assert coeff[0] != "0" and coeff[-1] != "0"
        first, last = decade(lo), decade(hi)
        crossings += first != last
        for n in range(1, len(coeff) + 1):
            candidates = []
            for order in range(first, last + 1):
                unit = Fraction(10)**(order - n + 1)
                a, b = lo / unit, hi / unit
                lower = max(10**(n-1), -(-a // 1) + (raw % 2 and a.denominator == 1))
                upper = min(10**n - 1, b // 1 - (raw % 2 and b.denominator == 1))
                if lower > upper:
                    continue
                nearest = v // unit
                for c in {max(lower, min(upper, nearest)), max(lower, min(upper, nearest + 1))}:
                    candidates.append((abs(c * unit - v), c % 2, c * unit))
            if n < len(coeff):
                assert not candidates, (width, raw, text, n, candidates)
            else:
                candidates.sort()
                assert candidates and candidates[0][2] == x, (width, raw, text, candidates)
                ties += len(candidates) > 1 and candidates[0][0] == candidates[1][0]
    assert ties >= 2 and crossings > 0
    print(f"binary{width}: exact digit-count audit on {len(patterns)} cells, "
          f"{crossings} decade crossings and {ties} equidistant decimal choices")


def grammar():
    # Independent regular grammar over a small alphabet, including empty input.
    syntactic = re.compile(r"[+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[Ee][+-]?[0-9]+)?")
    inputs = ["".join(chars) for n in range(5) for chars in itertools.product("01.e+- ", repeat=n)]
    observed = batch("queries", ["dP" + s for s in inputs])
    assert batch("queries", ["dc" + s for s in inputs]) == observed
    for s, result in zip(inputs, observed):
        assert bool(syntactic.fullmatch(s)) == (result != "INVALID"), (s, result)
    print(f"{len(inputs)} grammar witnesses")


if __name__ == "__main__":
    inspect(32, 23, 127)
    inspect(64, 52, 1023)
    grammar()

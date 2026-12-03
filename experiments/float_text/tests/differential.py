"""Deterministic source-width library comparisons and exact midpoint probes."""
import ctypes
import math
import random
import struct
import subprocess
from fractions import Fraction
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
rng = random.Random(31258)
libc = ctypes.CDLL(None)
for function, kind in [(libc.strtof, ctypes.c_float), (libc.strtod, ctypes.c_double)]:
    function.argtypes = [ctypes.c_char_p, ctypes.POINTER(ctypes.c_char_p)]
    function.restype = kind


def batch(exe, lines):
    out = subprocess.run([ROOT / "bin" / exe], input="\n".join(lines) + "\n",
                         text=True, check=True, capture_output=True).stdout.splitlines()
    assert len(out) == len(lines), (exe, len(out), len(lines))
    return out


def check(queries, expected):
    actual = batch("queries", queries)
    for query, got, want in zip(queries, actual, expected):
        assert got == want, (query, got, want)


def decimal(dyadic):
    k = dyadic.denominator.bit_length() - 1
    return str(dyadic.numerator * 5**k), k


def run(w, n, f, bias):
    sign = 1 << (n - 1)
    infinity = (2 * bias + 1) << f
    mags = {0, 1, 2, 3, infinity - 1, infinity - 2}
    for field in range(1, 2 * bias + 1):
        mags.update((field << f) + offset for offset in [-1, 0, 1])
    mags.update(rng.randrange(infinity) for _ in range(8000))
    bits = [mag + (sign if rng.randrange(2) else 0) for mag in sorted(mags)]
    expected = batch("oracle", [f"{w} {b}" for b in bits])
    for mode in ("F", "C", "Z"):
        check([f"{w}{mode}{b}" for b in bits], expected)
    for mode in ("P", "c"):
        check([f"{w}{mode}{s}" for s in expected], [str(b) for b in bits])
    check([f"{w}f{b}" for b in bits[::23]], expected[::23])

    probes, answers = [], []

    def add(s, value):
        probes.append(s)
        answers.append(str(value))

    # Neighbours of exact ties, including a nonzero digit far below 10**-1075.
    for mag in [0, 1, (1 << f) - 1, 1 << f, infinity - 1] + rng.sample(sorted(mags), 220):
        field, frac = divmod(mag, 1 << f)
        m = frac + ((1 << f) if field else 0)
        midpoint = (2 * m + 1) * Fraction(2) ** (max(1, field) - bias - f - 1)
        coefficient, k = decimal(midpoint)
        for offset in [-1, 0, 1]:
            raw = mag + (offset > 0 or (offset == 0 and mag % 2))
            word = "OVERFLOW" if raw == infinity else raw
            add(f"{int(coefficient) * 10 + offset}e-{k + 1}", word)
        tied = mag + mag % 2
        add("-" + coefficient + f"e-{k}", "OVERFLOW" if tied == infinity else sign + tied)
        add(coefficient + "0" * 1600 + f"1e-{k+1601}",
            "OVERFLOW" if mag + 1 == infinity else mag + 1)

    parser = libc.strtof if w == "s" else libc.strtod
    for _ in range(6000):
        count = rng.choice([1, 7, 9, 16, 17, 18, 19, 30, 200])
        digits = "".join(str(rng.randrange(10)) for _ in range(count))
        point = rng.randrange(count + 1)
        s = ("-" if rng.randrange(2) else "") + digits[:point] + "." + digits[point:]
        s += "E" + str(rng.randint(-55, 50) if w == "s" else rng.randint(-340, 320))
        value = parser(s.encode(), None)
        add(s, "OVERFLOW" if math.isinf(value) else int.from_bytes(
            struct.pack(">f" if w == "s" else ">d", value), "big"))
    add("1" + "0" * 5000 + "e-5000", bias << f)
    add("0." + "0" * 5000 + "1e5001", bias << f)
    for s in ["-1e-" + "9" * 2000, "-0e" + "9" * 2000]:
        add(s, sign)
    for s in [".", "-.", "1+2", "12e-", "3.e+0x", "1e1.2", "NaN", "Inf", "1\t", "１"]:
        add(s, "INVALID")
    for mode in ("P", "c"):
        check([w + mode + s for s in probes], answers)
    check([w + "p" + s for s in probes[::5]], answers[::5])
    print(f"binary{n}: {len(bits)} shortest strings and round trips, {len(probes)} parse probes")


if __name__ == "__main__":
    run("s", 32, 23, 127)
    run("d", 64, 52, 1023)

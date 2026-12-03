"""Compare native finite shortest images and decimal parsing on common inputs."""

import argparse
import collections
import ctypes
import decimal
from fractions import Fraction
import math
import os
from pathlib import Path
import random
import statistics
import struct
import subprocess

ROOT = Path(__file__).resolve().parents[1]
EXE = ROOT / "bin/compare_conversions"
ENGINES = ["spark", "cox", "zig", "zmij", "zmij_default", "zmij_port"]


def lines(cmd, data):
    p = subprocess.run(
        cmd, text=True, input="\n".join(data) + "\n", stdout=subprocess.PIPE, check=True
    )
    output = p.stdout.splitlines()
    assert len(output) == len(data), (cmd, len(output), len(data))
    return output


def key(s):
    # All outputs have <=17 significant digits. Keep the sign of zero.
    return decimal.Decimal(s).normalize().as_tuple()


def midpoint(raw, f, bias):
    field, significand = divmod(raw, 1 << f)
    if field:
        significand += 1 << f
    return (2 * significand + 1) * Fraction(2) ** (max(1, field) - bias - f - 1)


def parse_probes(w, f, bias, infinity, sign, rng):
    inputs, expected = [], []

    def add(s, v):
        inputs.append("P" + s)
        expected.append(str(v))

    for raw in [0, 1, (1 << f) - 1, 1 << f, infinity - 1] + [
        rng.randrange(infinity) for _ in range(128)
    ]:
        m = midpoint(raw, f, bias)
        k = m.denominator.bit_length() - 1
        coef = m.numerator * 5**k
        for offset in [-1, 0, 1]:
            rounded = raw + (offset > 0 or (offset == 0 and raw % 2))
            for neg in [False, True]:
                add(
                    ("-" if neg else "") + f"{coef*10+offset}e-{k+1}",
                    "OVERFLOW" if rounded == infinity else rounded + sign * neg,
                )
        add(
            str(coef) + "0" * 1600 + f"1e-{k+1601}",
            "OVERFLOW" if raw + 1 == infinity else raw + 1,
        )

    libc = ctypes.CDLL(None)
    parser = libc.strtof if w == "s" else libc.strtod
    parser.restype = ctypes.c_float if w == "s" else ctypes.c_double
    parser.argtypes = [ctypes.c_char_p, ctypes.c_void_p]
    for _ in range(8000):
        digits = "".join(
            str(rng.randrange(10))
            for _ in range(rng.choice([1, 8, 17, 18, 19, 20, 70]))
        )
        exp = rng.randint(-55, 50) if w == "s" else rng.randint(-340, 320)
        s = ("-" if rng.randrange(2) else "") + digits[0] + "." + digits[1:] + f"e{exp}"
        v = parser(s.encode(), None)
        add(
            s,
            (
                "OVERFLOW"
                if math.isinf(v)
                else int.from_bytes(struct.pack(">f" if w == "s" else ">d", v), "big")
            ),
        )
    return inputs, expected


def compare(n, f, bias):
    rng = random.Random(37793 + n)
    width = f"binary{n}"
    w = "s" if n == 32 else "d"
    infinity, sign = (2 * bias + 1) << f, 1 << (n - 1)
    mags = set(range(257)) | {infinity - 1, infinity - 2}
    for field in range(1, 2 * bias + 1):
        mags.update((field << f) + k for k in [-1, 0, 1])
    bits = sorted(
        {r + sign * j for r in mags for j in (0, 1)}
        | {rng.randrange(infinity) + rng.randrange(2) * sign for _ in range(100000)}
    )
    expected = lines([ROOT / "bin/oracle"], [f"{w} {r}" for r in bits])
    keys = [key(s) for s in expected]
    inputs, answers = parse_probes(w, f, bias, infinity, sign, rng)
    failed = False
    for e in ENGINES:
        if e == "zmij_port" and n != 64:
            continue
        output = lines([EXE, e, width], [f"F{r}" for r in bits])
        errors = [
            (bits[i], s, expected[i]) for i, s in enumerate(output) if key(s) != keys[i]
        ]
        spelling = sum(s != t for s, t in zip(output, expected))
        print(
            f"{width} {e}: {len(bits)} format, {len(errors)} numeric differences, {spelling} spelling differences",
            flush=True,
        )
        if errors:
            print(errors[:4])
        # Parse the actual emitted spelling, including any extra signs,
        # exponent conventions, or deviations from the known-shortest decimal.
        back = lines([EXE, "spark", width], ["P" + s for s in output])
        lost = [
            i for i, (got, raw) in enumerate(zip(back, bits)) if got.strip() != str(raw)
        ]
        print(f"  {len(lost)} emitted strings fail to round-trip")
        if lost:
            power = sum(bits[i] % (1 << f) == 0 for i in lost)
            print(f"  {power} failures at zero-fraction encodings")
            i = lost[0]
            print(f"  example: 0x{bits[i]:x} -> {output[i]} -> {back[i].strip()}")
        failed |= bool(lost)
        failed |= bool(errors)
        if e.startswith("zmij"):
            continue
        result = lines([EXE, e, width], ["P" + s for s in expected] + inputs)
        wrong = [
            (i, a, b)
            for i, (a, b) in enumerate(zip(result, list(map(str, bits)) + answers))
            if a.strip() != b
        ]
        print(f"  {len(result)} parse, {len(wrong)} bit/status differences", flush=True)
        for i, a, b in wrong[:4]:
            print((expected[i] if i < len(bits) else inputs[i - len(bits)])[:100], a, b)
        failed |= bool(wrong)
    return failed


def bench():
    # Pin on Linux; interleave methods and report wall-clock medians.
    if hasattr(os, "sched_setaffinity"):
        cpu = min(os.sched_getaffinity(0))
        os.sched_setaffinity(0, {cpu})
        print(f"CPU {cpu}", flush=True)
    jobs = [
        (e, w, op)
        for e in ENGINES
        for w in ("binary32", "binary64")
        for op in ("format", "parse")
        if (op == "format" or not e.startswith("zmij"))
        and (e != "zmij_port" or w == "binary64")
    ]
    rng = random.Random(37793)
    samples = collections.defaultdict(list)
    checksums = {}
    for _ in range(7):
        rng.shuffle(jobs)
        for job in jobs:
            elapsed, count, checksum = subprocess.check_output(
                [EXE, *job, "64"], text=True
            ).split()
            samples[job].append(float(elapsed) * 1e9 / int(count))
            assert checksums.setdefault(job, checksum) == checksum
    for job in sorted(samples):
        xs = samples[job]
        print(
            *job, f"{statistics.median(xs):.2f} ns/value [{min(xs):.2f}, {max(xs):.2f}]"
        )
    for w in ("binary32", "binary64"):
        assert len({checksums[e, w, "parse"] for e in ("spark", "cox", "zig")}) == 1
        assert checksums["spark", w, "format"] == checksums["cox", w, "format"]


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--bench", action="store_true")
    if ap.parse_args().bench:
        bench()
    else:
        errors32 = compare(32, 23, 127)
        errors64 = compare(64, 52, 1023)
        raise SystemExit(int(errors32 or errors64))

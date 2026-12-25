#!/usr/bin/env python3
"""Compare single-byte patterns against explicit Latin-1 character sets."""

from collections import Counter
from itertools import product
from pathlib import Path
import argparse
import subprocess


def band(lo, hi):
    return set(range(lo, hi + 1))


def variants(values, insensitive):
    if not insensitive:
        return values
    return values | {lower(c) for c in values} | {upper(c) for c in values}


all_bytes = band(0, 255)
capital = band(65, 90) | band(192, 214) | band(216, 222)
small = {c + 32 for c in capital} | {223, 255}
digits = band(48, 57)
word = capital | small | digits | {95}
spaces = band(9, 13) | {32}
printing = band(32, 126) | spaces
controls = band(0, 31) | band(127, 159)


def lower(c):
    return c + 32 if c in capital else c


def upper(c):
    return c - 32 if c - 32 in capital else c


def patterns():
    classes = dict(
        alpha=capital | small,
        alnum=word,
        word=word,
        ascii=band(0, 127),
        cntrl=controls,
        digit=digits,
        graph=all_bytes - controls,
        lower=small,
        print=printing,
        punct=printing - word - spaces,
        space=spaces,
        upper=capital,
        xdigit=digits | band(65, 70) | band(97, 102),
    )
    for f in range(2):
        for (name, values), inner, outer in product(classes.items(), ("", "^"), ("", "^")):
            e = f"[{outer}[:{inner}{name}:]]".encode()
            members = variants(all_bytes - values if inner else values, f)
            yield "P", f, e, all_bytes - members if outer else members
        for k, values in (("s", spaces), ("d", digits), ("w", word)):
            for key, members in [(k, values), (k.upper(), all_bytes - values)]:
                e = ("\\" + key).encode()
                yield "P", f, e, members
                yield "P", f, b"[" + e + b"]", members
        for kind in "RGP":
            meta = {"R": rb"\()[].*+?|^$", "G": rb"\[]{}?*,", "P": rb"\()[].*+?{}^$|"}[kind]
            # NUL is outside the documented Regpat source alphabet.
            for c in range(1, 256):
                e = (b"\\" if c in meta else b"") + bytes([c])
                yield kind, f, e, variants({c}, f)
            for (lo, hi), neg in product(
                (
                    (1, 31),
                    (32, 90),
                    (65, 122),
                    (97, 255),
                    (128, 255),
                    (192, 214),
                    (192, 255),
                    (224, 246),
                    (1, 255),
                ),
                (False, True),
            ):
                e = (b"[^" if neg else b"[") + bytes([lo, 45, hi, 93])
                if f and kind != "P":
                    members = {c for c in all_bytes if lower(lo) <= lower(c) <= lower(hi)}
                else:
                    members = variants(band(lo, hi), f)
                yield kind, f, e, all_bytes - members if neg else members


def opcode(k, e):
    # GNAT.Regpat calls Character'Succ on the upper endpoint even when it
    # is Character'Last. Skip that comparator only, retaining the oracle.
    return "S" if k == "P" and e.endswith(b"-\xff]") else k


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    root = Path(__file__).resolve().parents[1]
    parser.add_argument("--binary", type=Path, default=root / "bin/release/check_patterns")
    parser.add_argument("--details", type=Path)
    args = parser.parse_args()
    header = "256\n" + "".join(f"{c:02x}\n" for c in range(256))
    cases = list(patterns())
    differences = Counter()
    log = args.details.open("w") if args.details else None
    try:
        for i in range(0, len(cases), 64):
            block = cases[i : i + 64]
            inputs = "".join(f"{opcode(k, e)}{flag}{e.hex()}\n" for k, flag, e, _ in block)
            rows = subprocess.run(
                [args.binary],
                input=header + inputs,
                text=True,
                check=True,
                timeout=90,
                stdout=subprocess.PIPE,
            ).stdout.splitlines()
            if len(rows) != len(block) * 256:
                raise RuntimeError(f"wrong number of replies in block {i}")
            replies = iter(rows)
            for k, flag, e, members in block:
                yes = "Y 1 1" + " 0 0" * 4 if k == "P" else "Y"
                for c in range(256):
                    pair = next(replies).split("|")
                    expected = yes if c in members else "N"
                    for source, result in zip(("spark", "gnat"), pair, strict=True):
                        if result == "-" and source == "gnat" and opcode(k, e) == "S":
                            differences["skipped", k] += 1
                            continue
                        if result != expected:
                            differences[source, k] += 1
                            if differences[source, k] <= 4:
                                print(source, k, flag, e, c, result, "expected", expected)
                            if log:
                                print(
                                    source,
                                    k,
                                    flag,
                                    e.hex(),
                                    c,
                                    result,
                                    expected,
                                    sep="\t",
                                    file=log,
                                )
    finally:
        if log:
            log.close()
    print(len(cases), "patterns x 256 bytes")
    for k in "RGP":
        print(
            k,
            "SPARK discrepancies",
            differences["spark", k],
            "GNAT discrepancies",
            differences["gnat", k],
            "skipped",
            differences["skipped", k],
        )
    if any(differences["spark", k] for k in "RGP"):
        raise SystemExit(1)


if __name__ == "__main__":
    main()

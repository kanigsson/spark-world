#!/usr/bin/env python3
"""Check a common byte-language subset with a third, independent implementation.

GNAT is an additional comparator. A discrepancy with Python fails the run.
Only generate constructs whose meaning is shared, and spell out every rewrite
of grammar or flags below. Ada-specific cases live in test_patterns.
"""

import argparse
from collections import Counter
import itertools as it
from pathlib import Path
import random
import re
import subprocess


ROOT = Path(__file__).resolve().parents[1]


def patterns():
    # Yield engine, flags, Ada pattern and its Python spelling.
    for f in (0, 1):
        yield "R", f, "", ".*"  # GNAT.Regexp special case
        yield "G", f, "", ".*"
        for left, right, count in it.product(
            ("a", "A", ".", "[a-c]", "[^a]", "(a|b)", "(a?|bb)", r"\*"),
            ("a", "b", "ab?", ".b", "[A-Z0-9]", "(a|ab)+", "a*"),
            ("", "?", "*", "+"),
        ):
            e = left + count + right
            yield "R", f, e, e
            yield "R", f, "(" + e + "|a)*", "(" + e + "|a)*"
        # Build the regexp for each glob from independently chosen pieces.
        glob_atoms = (
            ("a", "a"),
            ("A", "A"),
            ("?", "."),
            ("*", ".*"),
            ("[a-c]", "[a-c]"),
            ("[^a]", "[^a]"),
            (r"\*", r"\*"),
            ("{a,b}", "(?:a|b)"),
            ("{ab,a*}", "(?:ab|a.*)"),
        )
        for parts in it.product(glob_atoms, repeat=3):
            yield "G", f, "".join(x for x, _ in parts), "".join(y for _, y in parts)
    for atom, quantifier, suffix in it.product(
        ("a", "[ab]", ".", r"\w", "(a)", "(ab|a)", "(?:ab)", "(a|b)"),
        ("*", "+", "?", "{2}", "{1,}", "{1,2}", "{0,0}", "{0,3}"),
        ("a", "b", "[a]", "aa", "ab", "(a?)", "(a*)", ""),
    ):
        for preference in ("", "?"):
            e = "^" + atom + quantifier + preference + suffix + "$"
            yield "P", 0, e, e[:-1] + r"\Z"
    for f in range(8):
        for e in (
            r"(a|aa)b$",
            r"(a|ab)b\1",
            r"(a*)b\1",
            r"(a?)\1x",
            r"\b(a+)\b",
            r"(\d+)(\D+)",
            r"\s+\w*",
            r"^a.b$",
            r"a.*?b",
            r"^(\w*)",
            r"(a+?)(a*)",
            r"([a-b])\1{1,2}?",
            r"(a|b)+\1",
            r"(a)?b\1",
            r"(a)((b)?c)+",
            r"^\w+(?:\s+\w+)*$",
            r"\Aa.*\G",
            r"([a-z])\1+",
        ):
            py = e.replace(r"\G", r"\Z")
            if not (f & 4):
                py = py.replace("$", r"\Z")
            yield "P", f, e, py

    rng = random.Random(5054)
    for _ in range(1200):
        pieces = []
        for _ in range(rng.randint(1, 4)):
            x = rng.choice(["a", "b", ".", "[ab]", "[^a]", "(a|b)", "(ab)", "(aa|a)", "((ab)|a)"])
            y = rng.choice(["", "*", "?", "+?", "??", "*?", "{1,2}", "{2,}?", "{0,3}?"])
            pieces.append(x + y)
        e = "".join(pieces)
        if e.count("(") <= 4:
            yield "P", rng.randrange(8), e, e


def expected(engine, regex, text, origin=1):
    if engine != "P":
        return "Y" if regex.fullmatch(text) else "N"
    m = regex.search(text)
    if m is None:
        return "N"
    spans = [
        " 0 0" if start == -1 else f" {origin + start} {origin + stop - 1}"
        for start, stop in m.regs
    ]
    return "Y" + "".join(spans) + " 0 0" * (5 - len(spans))


def difference(ada, other):
    if other == "E":
        return "compile"
    if other == "X":
        return "exception"
    if ada[:1] != other[:1]:
        return "boolean"
    if ada == "N":
        return "stale-on-failure"
    return "span" if ada.split()[:3] != other.split()[:3] else "captures"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--details", type=Path)
    parser.add_argument("--binary", type=Path, default=ROOT / "bin/release/check_patterns")
    args = parser.parse_args()
    cases = list(dict.fromkeys(patterns()))
    subjects = [bytes(word) for length in range(7) for word in it.product(b"ab", repeat=length)] + [
        b"A",
        b"AB",
        b"Aa",
        b"AA",
        b"B",
        b"c",
        b"aBc",
        b"ababc",
        b"ZZ",
        b"\n",
        b"a\nb",
        b"b\na",
        b"a\n",
        b"_",
        b"12 ab",
        b"a b",
        b"a\tb",
        b"1",
        b"*",
        b"\0",
        b"foo",
        b"x",
        b"ab\nba",
        b"b\0a",
    ]
    header = str(len(subjects)) + "\n" + "".join(s.hex() + "\n" for s in subjects)
    mismatches, gnat, totals = Counter(), Counter(), Counter()
    log = args.details.open("w") if args.details else None
    try:
        for first in range(0, len(cases), 128):
            block = cases[first : first + 128]
            patterns_in = "".join(f"{kind}{f}{e.encode().hex()}\n" for kind, f, e, _ in block)
            output = subprocess.run(
                [args.binary],
                input=header + patterns_in,
                text=True,
                stdout=subprocess.PIPE,
                check=True,
                timeout=90,
            ).stdout.splitlines()
            if len(output) != len(subjects) * len(block):
                raise RuntimeError(f"wrong number of replies in block {first}")
            replies = iter(output)
            for kind, f, e, py in block:
                flags = re.I if f & 1 else 0
                if kind != "P" or f & 2:
                    flags |= re.S
                if f & 4:
                    flags |= re.M
                regex = re.compile(py.encode(), flags)
                for s in subjects:
                    totals[kind] += 1
                    ada, runtime = next(replies).split("|")
                    ref = expected(kind, regex, s)
                    if ada != ref:
                        mismatches[kind] += 1
                        if mismatches[kind] <= 8:
                            print("SPARK discrepancy", kind, f, e, s, ada, ref)
                    if runtime != ref:
                        gnat[kind, difference(ref, runtime)] += 1
                    if log and (ada != ref or runtime != ref):
                        print(kind, f, e, repr(s), ada, runtime, ref, sep="\t", file=log)
    finally:
        if log:
            log.close()
    print(len(cases), "pattern/flag combinations x", len(subjects), "subjects")
    for k, name in [("R", "regular"), ("G", "glob"), ("P", "ordered")]:
        delta = {reason: n for (engine, reason), n in sorted(gnat.items()) if engine == k}
        print(name, totals[k], "SPARK discrepancies", mismatches[k], "GNAT discrepancies", delta)
    if mismatches:
        raise SystemExit(1)


if __name__ == "__main__":
    main()

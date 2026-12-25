"""Check shifted windows, full-string anchors, line anchors and submatches."""

import argparse
from collections import Counter
from itertools import product
from pathlib import Path
import re
import subprocess

from differential import ROOT, difference, expected

ORIGIN = 7
WIDTH = 4
PATTERNS = (
    "a",
    "(a+)",
    "(a?)(b)",
    "(.+?)b",
    "^(a+)",
    "(a+)$",
    "^a*$",
    "^$",
    "^",
    "$",
    r"\Aa",
    r"a\G",
    r"\G",
    r"\A.*\G",
    r"\b(\w+)\b",
    r"\b",
    r"(a)\1",
    "(a|ab)*",
    "(?:ab)?",
    "a{1,2}?a$",
    r"(.*?)(\d)",
    r"[^a]*?",
    r"(a+)b\1",
    "",
    "a|$",
)


def oracle(expression, flags, left, right, text):
    """Bound normal consumption while preserving context for ^ and $."""
    # Only the listed patterns are used. Every anchor occurs outside classes.
    at_start = left == 0
    at_end = right == len(text)
    multiline = bool(flags & 4)
    # If the preceding byte is LF, ^ may match at the left window edge.
    bol = at_start or (multiline and text[left - 1] == 10)
    begin = "^" if bol else (r"(?<=\n)" if multiline else "(?!)")
    if at_end:
        end = "$" if multiline else r"\Z"
    else:
        end = r"(?=\n)" if multiline else "(?!)"
    expr = expression.replace(r"\A", r"\A" if at_start else "(?!)")
    expr = expr.replace(r"\G", r"\Z" if at_end else "(?!)")
    if expr.startswith("^"):
        expr = begin + expr[1:]
    expr = expr.replace("$", end)
    opts = (re.I if flags & 1 else 0) | (re.S if flags & 2 else 0) | (re.M if multiline else 0)
    return expected("P", re.compile(expr.encode(), opts), text[left:right], ORIGIN + left)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--binary", type=Path, default=ROOT / "bin/release/check_patterns")
    parser.add_argument("--details", type=Path)
    args = parser.parse_args()
    data = list(map(bytes, product(b"ab\n1A", repeat=WIDTH)))
    requests = list(product(range(8), PATTERNS))
    payload = str(len(data)) + "\n" + "".join(text.hex() + "\n" for text in data)
    payload += "".join(f"P{f}{e.encode().hex()}\n" for f, e in requests)
    windows = [(l, r) for l in range(WIDTH + 1) for r in range(l, WIDTH + 1)]
    differences = Counter()
    log = args.details.open("w") if args.details else None
    try:
        for l, r in windows:
            output = subprocess.run(
                [args.binary, str(ORIGIN), str(ORIGIN + l), str(ORIGIN + r - 1)],
                text=True,
                input=payload,
                stdout=subprocess.PIPE,
                check=True,
                timeout=90,
            ).stdout.splitlines()
            for ((f, e), s), row in zip(product(requests, data), output, strict=True):
                left, right = row.split("|")
                ref = oracle(e, f, l, r, s)
                if left != ref:
                    differences["spark"] += 1
                    if differences["spark"] <= 8:
                        print("SPARK", f, e, repr(s), l, r, left, ref)
                if right != ref:
                    differences["gnat_" + difference(ref, right)] += 1
                if log and (left != ref or right != ref):
                    print(f, e, repr(s), l, r, left, right, ref, sep="\t", file=log)
    finally:
        if log:
            log.close()
    print(len(requests) * len(data) * len(windows), "shifted window comparisons", dict(differences))
    if differences["spark"]:
        raise SystemExit(1)


if __name__ == "__main__":
    main()

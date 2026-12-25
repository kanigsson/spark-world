"""Check ordered, nullable group repetitions against a source-tree interpreter.

An empty iteration ends a repetition as soon as its minimum has been met
(see Match_Whilem in System.Regpat). Python's re can choose a different
path in that case. We use it only to test one unquantified atom at a time.
"""

import argparse
from dataclasses import dataclass
import itertools
from pathlib import Path
from random import Random
import re
import subprocess

from differential import ROOT

# (suffix, minimum, maximum), before the optional preference modifier.
COUNTS = [
    ("", 1, 1),
    ("?", 0, 1),
    ("*", 0, None),
    ("+", 1, None),
    ("{1,2}", 1, 2),
    ("{0,2}", 0, 2),
    ("{2}", 2, 2),
    ("{1,}", 1, None),
    ("{2,3}", 2, 3),
]


@dataclass(frozen=True)
class Piece:
    # The atom is an elementary expression, a group number to refer to,
    # or a list of alternatives. Each alternative is a list of pieces.
    atom: str | int | list
    slot: int = 0
    count: tuple = COUNTS[0]
    lazy: bool = False

    def source(self):
        if isinstance(self.atom, list):
            head = ("(" if self.slot else "(?:") + "|".join(map(render, self.atom)) + ")"
        elif isinstance(self.atom, int):
            head = "\\" + str(self.atom)
        else:
            head = self.atom.replace(r"\Z", r"\G")
        return head + self.count[0] + ("?" if self.lazy else "")


def render(seq):
    return "".join(x.source() for x in seq)


def generate(n):
    rng = Random(837200)

    def sequence(depth):
        nonlocal captures
        parts = []
        for _ in range(rng.randint(1, 2)):
            slot = 0
            if depth and rng.random() < 0.5:
                if rng.random() < 0.65:
                    captures += 1
                    slot = captures
                atom = [sequence(depth - 1)]
                if rng.random() < 0.42:
                    atom.append(sequence(depth - 1))
            else:
                atom = rng.choice(["a", "b", ".", "[ab]", "[^b]", r"\w", r"\b", r"\d", ""])
            if atom == "":
                continue
            count = COUNTS[0] if atom == r"\b" else rng.choice(COUNTS)
            parts.append(Piece(atom, slot, count, bool(count[0]) and rng.random() < 0.5))
        return parts

    seen = set()
    while len(seen) < n:
        captures = 0
        seq = sequence(2)
        if captures > 4 or not any(isinstance(x.atom, list) for x in seq):
            continue
        if captures and rng.random() < 0.3:
            seq.append(Piece(rng.randint(1, captures)))
        if rng.random() < 0.5:
            seq.insert(0, Piece("^"))
        if rng.random() < 0.5:
            seq.append(Piece(r"\Z"))
        source = render(seq)
        if len(source) <= 40 and source not in seen:
            seen.add(source)
            yield rng.randrange(4), source, seq


def interpret(seq, flags, text):
    opts = (re.I if flags & 1 else 0) | (re.S if flags & 2 else 0)

    def series(parts, pos, regs):
        if not parts:
            yield pos, regs
        else:
            for end, out in repeat(parts[0], pos, regs, 0):
                yield from series(parts[1:], end, out)

    def once(part, pos, regs):
        if isinstance(part.atom, list):
            for branch in part.atom:
                for end, out in series(branch, pos, regs):
                    if part.slot:
                        out = {**out, part.slot: (pos, end)}
                    yield end, out
        else:
            if isinstance(part.atom, int):
                if part.atom not in regs:
                    return
                lo, hi = regs[part.atom]
                elementary = re.escape(text[lo:hi])
            else:
                elementary = part.atom.encode()
            match = re.compile(elementary, opts).match(text, pos)
            if match:
                yield match.end(), regs

    def repeat(part, pos, regs, n):
        _, low, high = part.count
        if n >= low and part.lazy:
            yield pos, regs
        if high is None or n < high:
            for end, out in once(part, pos, regs):
                if end == pos and n + 1 >= low:
                    yield end, out
                else:
                    yield from repeat(part, end, out, n + 1)
        if n >= low and not part.lazy:
            yield pos, regs

    for start in range(len(text) + 1):
        for end, regs in series(seq, start, {}):
            regs = {**regs, 0: (start, end)}
            return "Y" + "".join(
                f" {regs[i][0] + 1} {regs[i][1]}" if i in regs else " 0 0" for i in range(5)
            )
    return "N"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--binary", type=Path, default=ROOT / "bin/release/check_patterns")
    parser.add_argument("--patterns", type=int, default=5000)
    args = parser.parse_args()
    subjects = [bytes(w) for k in range(5) for w in itertools.product(b"ab", repeat=k)] + [
        b"A",
        b"A1",
        b"\na",
        b"ba\n",
        b"\n",
        b"a1",
        b"0a1",
        b"_",
    ]
    header = str(len(subjects)) + "\n" + "".join(s.hex() + "\n" for s in subjects)
    cases = list(generate(args.patterns))
    bad = 0
    for start in range(0, len(cases), 100):
        block = cases[start : start + 100]
        payload = header + "".join(f"S{f}{e.encode().hex()}\n" for f, e, _ in block)
        rows = subprocess.run(
            [args.binary],
            input=payload,
            text=True,
            stdout=subprocess.PIPE,
            check=True,
            timeout=60,
        ).stdout.splitlines()
        for ((flags, exp, seq), text), row in zip(
            itertools.product(block, subjects), rows, strict=True
        ):
            ref = interpret(seq, flags, text)
            actual = row.split("|")[0]
            if ref != actual:
                bad += 1
                if bad <= 8:
                    print(flags, exp, text, actual, ref)
    print(len(cases) * len(subjects), "nested comparisons", bad, "discrepancies")
    if bad:
        raise SystemExit(1)


if __name__ == "__main__":
    main()

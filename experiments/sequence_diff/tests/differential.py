"""Compare both metrics and both sides of the Ukkonen cutoff with RapidFuzz."""

from itertools import product
from pathlib import Path
from random import Random
import subprocess

from rapidfuzz.distance import Indel, Levenshtein


def cases():
    words = ["".join(p) for n in range(5) for p in product("ab", repeat=n)]
    for a, b in product(words, repeat=2):
        for limit in range(max(len(a), len(b)) + 2):
            yield a, b, limit
    rng = Random(67)
    for _ in range(500):
        a, b = ("".join(rng.choices("acgt", k=rng.randrange(160))) for _ in range(2))
        yield a, b, rng.randrange(max(len(a), len(b)) + 2)
    yield "kitten", "sitting", 536870911


def main():
    inputs = list(cases())
    result = subprocess.run(
        [Path(__file__).resolve().parents[1] / "bin/distances_cli"],
        input="".join(f"{a}\n{b}\n{k}\n" for a, b, k in inputs),
        text=True, capture_output=True, check=True,
    )
    for (a, b, k), line in zip(inputs, result.stdout.splitlines(), strict=True):
        distance = Levenshtein.distance(a, b)
        expected = [Indel.distance(a, b), distance, min(distance, k + 1)]
        actual = list(map(int, line.split()))
        if actual != expected:
            raise AssertionError((a, b, k, actual, expected))
    print(f"RapidFuzz matched all three outputs on {len(inputs)} cases.")


if __name__ == "__main__":
    main()

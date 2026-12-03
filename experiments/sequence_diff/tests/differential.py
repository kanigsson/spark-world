"""Compare both metrics and both sides of the Ukkonen cutoff with RapidFuzz."""

from itertools import product
from pathlib import Path
from random import Random
import subprocess

from rapidfuzz.distance import Indel, Levenshtein, LCSseq


def cases():
    words = ["".join(p) for n in range(5) for p in product("ab", repeat=n)]
    for a, b in product(words, repeat=2):
        for limit in range(max(len(a), len(b)) + 2):
            yield a, b, limit
    rng = Random(67)
    for _ in range(500):
        a, b = ("".join(rng.choices("acgt", k=rng.randrange(160))) for _ in range(2))
        yield a, b, rng.randrange(max(len(a), len(b)) + 2)
    for n in (1, 63, 64, 65, 127, 128, 129, 191, 192, 193):
        a = ("abcd" * n)[:n]
        for b in ("", a, a[::-1], a[1:], "!" * (n + 7), "xyz" + a):
            yield a, b, n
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
        expected = [Indel.distance(a, b), distance, min(distance, k + 1), distance]
        actual = list(map(int, line.split()))
        if actual != expected:
            raise AssertionError((a, b, k, actual, expected))
    print(f"RapidFuzz matched all four outputs on {len(inputs)} cases.")

    pairs = list(dict.fromkeys((a, b) for a, b, _ in inputs))
    result = subprocess.run(
        [Path(__file__).resolve().parents[1] / "bin/subsequences_cli"],
        input="".join(f"{a}\n{b}\n" for a, b in pairs), text=True, capture_output=True, check=True,
    )
    for (a, b), line in zip(pairs, result.stdout.splitlines(), strict=True):
        cost, length, *offsets = map(int, line.split())
        assert cost == Indel.distance(a, b)
        assert length == LCSseq.similarity(a, b) and len(offsets) == 2 * length
        x = y = 0
        for u, v in zip(offsets[::2], offsets[1::2], strict=True):
            assert x < u <= len(a) and y < v <= len(b) and a[u - 1] == b[v - 1]
            x, y = u, v
    print(f"RapidFuzz matched all {len(pairs)} LCS lengths and Myers costs. All matches and scripts replayed.")


if __name__ == "__main__":
    main()

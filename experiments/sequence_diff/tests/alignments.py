"""Verify the alignment scores with Biopython and replay every emitted move."""

from itertools import product
from pathlib import Path
import subprocess

from Bio.Align import PairwiseAligner


def main():
    words = ["".join(p) for n in range(4) for p in product("ab", repeat=n)]
    weights = [(2, -1, 2), (1, -3, 1), (0, 1, 0), (-2, -1, 1)]
    cases = list(product(words, words, weights))
    cases += [("xxabcqq", "yzabczz", (3, -2, 2)),
              ("abba", "baba", (2**31 - 1, -(2**31), 2**31 - 1))]
    result = subprocess.run(
        [Path(__file__).resolve().parents[1] / "bin/alignments_cli"],
        input="".join(f"{a}\n{b}\n{v}\n{w}\n{g}\n" for a, b, (v, w, g) in cases),
        text=True, capture_output=True, check=True,
    )
    lines = result.stdout.splitlines()
    for ((a, b, (v, w, g)), mode), line in zip(product(cases, ("global", "local")), lines, strict=True):
        fields = line.split()
        x, y, ex, ey, score = map(int, fields[:5])
        if a and b:
            aligner = PairwiseAligner(mode=mode, match_score=v, mismatch_score=w, gap_score=-g)
            expected = aligner.score(a, b)
        else:
            expected = -g * (len(a) + len(b)) if mode == "global" else 0
        assert score == expected, (a, b, mode, score, expected)
        if mode == "global":
            assert (x, y, ex, ey) == (0, 0, len(a), len(b))
        assert 0 <= x <= ex <= len(a) and 0 <= y <= ey <= len(b)
        replay = 0
        for move in fields[5] if len(fields) > 5 else "":
            assert move in "PDI"
            replay += (v if a[x] == b[y] else w) if move == "P" else -g
            x += move != "I"
            y += move != "D"
        assert (x, y, replay) == (ex, ey, score)
    print(f"Checked both alignment scores and paths on {len(cases)} input/scoring triples.")


if __name__ == "__main__":
    main()

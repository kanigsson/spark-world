"""Time established libraries on the same two inputs as the native benchmark."""

from statistics import median
from timeit import repeat

from Bio.Align import PairwiseAligner
from rapidfuzz.distance import Indel, Levenshtein


def fixtures(size):
    a = "".join(chr(97 + (i // 13 + i % 3) % 7) for i in range(1, size + 1))
    b = "".join("z" if i % 53 == 0 else c for i, c in enumerate(a, 1))
    yield "near", a, b
    a = "".join(chr(32 + (i * 29 + i // 17) % 83) for i in range(1, size + 1))
    yield "reverse", a, a[::-1]


def main():
    print("workload engine N compare_ms")
    for size in (256, 1536):
        for name, a, b in fixtures(size):
            calls = {
                "RapidFuzz_Indel_editops": lambda: Indel.editops(a, b),
                "RapidFuzz_Levenshtein": lambda: Levenshtein.distance(a, b),
                "RapidFuzz_Levenshtein_cutoff": lambda: Levenshtein.distance(a, b, score_cutoff=size // 53),
            }
            for mode in ("global", "local"):
                aligner = PairwiseAligner(mode=mode, match_score=2, mismatch_score=-1, gap_score=-1)
                calls["Biopython_" + mode] = lambda aligner=aligner: aligner.align(a, b)[0]
            for engine, call in calls.items():
                ms = median(repeat(call, number=12, repeat=5)) * 1000 / 12
                print(f"{name} {engine} {size} {ms:.4f}")


if __name__ == "__main__":
    main()

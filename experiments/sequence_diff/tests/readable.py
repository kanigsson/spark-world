"""Check recursive policy against a separate oracle, and placements against Git."""

from bisect import bisect_left
from collections import Counter
from pathlib import Path
from random import Random
import re
import subprocess
import tempfile

from rapidfuzz.distance import LCSseq


def anchors(a, b, method):
    prefix = suffix = 0
    while prefix < min(len(a), len(b)) and a[prefix] == b[prefix]:
        prefix += 1
    while suffix < min(len(a), len(b)) - prefix and a[-1-suffix] == b[-1-suffix]:
        suffix += 1
    if prefix or suffix:
        return [(i, i) for i in range(prefix)] + [
            (len(a)-suffix+i, len(b)-suffix+i) for i in range(suffix)
        ]
    counts = Counter(a)
    if method == "patience":
        counts_b = Counter(b)
        positions = [(i, b.index(c)) for i, c in enumerate(a) if counts[c] == counts_b[c] == 1]
        tails, heads, links = [], [], []
        for i, (_, y) in enumerate(positions):
            n = bisect_left(tails, y)
            links.append(heads[n-1] if n else None)
            tails[n:n+1] = [y]
            heads[n:n+1] = [i]
        chain = []
        k = heads[-1] if heads else None
        while k is not None:
            chain.append(positions[k])
            k = links[k]
        return chain[::-1]
    candidates = [(counts[c], j) for j, c in enumerate(b) if 0 < counts[c] <= 64]
    if not candidates:
        return []
    rarity = min(count for count, _ in candidates)

    def run(i, j):
        x, y, n = i, j, 1
        while x and y and a[x-1] == b[y-1]:
            x, y, n = x-1, y-1, n+1
        while x+n < len(a) and y+n < len(b) and a[x+n] == b[y+n]:
            n += 1
        return [(x+k, y+k) for k in range(n)]
    def runs():
        for count, j in candidates:
            if count == rarity:
                starts = [i for i, c in enumerate(a) if c == b[j]]
                for i in [starts[-1], *starts[:-1]]:
                    yield run(i, j)

    return max(runs(), key=len)


def verify(a, b, pairs, method):
    x = y = -1
    for u, v in pairs:
        assert x < u < len(a) and y < v < len(b) and a[u] == b[v]
        x, y = u, v
    plan = anchors(a, b, method)
    if not plan:
        assert len(pairs) == LCSseq.similarity(a, b)
        return
    x = y = k = 0
    for u, v in [*plan, (len(a), len(b))]:
        stop = k
        while stop < len(pairs) and pairs[stop][0] < u:
            stop += 1
        verify(a[x:u], b[y:v], [(i-x, j-y) for i, j in pairs[k:stop]], method)
        if u < len(a):
            assert pairs[stop] == (u, v)
        x, y, k = u+1, v+1, stop+1


def git_keeps(a, b, method, directory):
    old, new = directory / "old", directory / "new"
    old.write_text("".join(c+"\n" for c in a))
    new.write_text("".join(c+"\n" for c in b))
    p = subprocess.run(["git", "diff", "--no-index", "--no-ext-diff", "--no-color", "-U0",
                        f"--diff-algorithm={method}", old, new], capture_output=True, text=True)
    assert p.returncode == int(a != b), p.stderr
    x = y = 0
    pairs = []
    for start, n, target, m in re.findall(r"^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@", p.stdout, re.M):
        n, m = int(n or "1"), int(m or "1")
        u, v = int(start)-bool(n), int(target)-bool(m)
        assert u-x == v-y
        pairs.extend(zip(range(x, u), range(y, v)))
        x, y = u+n, v+m
    pairs.extend(zip(range(x, len(a)), range(y, len(b)), strict=True))
    return pairs


def main():
    # Unique interior anchors, repeated unambiguous runs, and empty sides.
    fixtures = [("", ""), ("abcd", ""), ("", "a"), ("axb", "cyxd"),
                ("abbbbc", "dbbbbe"), ("abCddEfg", "zbCxxEfy"),
                ("aabaaz", "cabaae")]
    cases = fixtures + [("axxxb", "bxxxa"), ("q"+"x"*65+"p", "r"+"x"*65+"s")]
    # An early rare seed can lose to a longer run. Separate runs can also
    # share a diagonal, with the later run extending farther.
    cases.extend([("abcde", "eabcd"), ("abXcdeY", "ZabWcde")])
    # The last source occurrence can lose to a run found at two earlier ones.
    cases.append(("baXbaYbqaR", "ZbaW"))
    # Exercise both sides of the histogram occurrence cap and a gap whose
    # insertion/deletion distance exceeds the short Myers traceback budget.
    cases.extend([("p"+"x"*64+"q", "s"+"x"*64+"r"), ("a"*70+"b"*70, "b"*70+"a"*70)])
    rng = Random(199)
    for _ in range(500):
        cases.append(tuple("".join(rng.choices("abcde", k=rng.randrange(32))) for _ in range(2)))
    proc = subprocess.run([Path(__file__).resolve().parents[1] / "bin/readable_cli"],
                          input="".join(f"{a}\n{b}\n" for a,b in cases), text=True, capture_output=True, check=True)
    lines = iter(proc.stdout.splitlines())
    agreements = {"patience": 0, "histogram": 0}
    with tempfile.TemporaryDirectory() as directory:
        for index, (a, b) in enumerate(cases):
            for method in ("patience", "histogram"):
                raw = list(map(int, next(lines).split()))
                assert len(raw) == len(a)
                pairs = [(i, n-1) for i,n in enumerate(raw) if n]
                verify(a, b, pairs, method)
                other = git_keeps(a, b, method, Path(directory))
                assert all(a[u] == b[v] for u, v in other)
                agreements[method] += (pairs == other)
                if index < len(fixtures):
                    assert pairs == other, (a, b, method, pairs, other)
    assert next(lines, None) is None
    print(f"Verified {2*len(cases)} recursive plans and script replays.")
    for method, count in agreements.items():
        print(f"{method}: Git chose identical keeps in {count}/{len(cases)} comparisons.")


if __name__ == "__main__":
    main()

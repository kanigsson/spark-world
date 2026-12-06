"""Exercise the byte CLI, GNU Git, and an independent edit-overlap oracle."""
from functools import lru_cache
from itertools import product
from pathlib import Path
import random
import subprocess
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "tools"))
import clitest

BIN = clitest.binary("MERGE_BIN", "bin/spark-merge")
checks = clitest.Checks()


def lines(data):
    parts = data.split(b"\n")
    return tuple([s + b"\n" for s in parts[:-1]] + ([parts[-1]] if parts[-1] else []))


def alternatives(base, side):
    """Enumerate every longest common subsequence alignment of two tiny files."""
    @lru_cache(None)
    def matches(i, j):
        if i == len(base) or j == len(side):
            return {()}
        paths = matches(i + 1, j) | matches(i, j + 1)
        if base[i] == side[j]:
            paths = paths | {((i, j),) + rest for rest in matches(i + 1, j + 1)}
        best = max(map(len, paths))
        return {p for p in paths if len(p) == best}

    for pairs in matches(0, 0):
        x = y = 0
        edits = []
        for u, v in (*pairs, (len(base), len(side))):
            if x != u or y != v:
                edits.append((x, u, side[y:v]))
            x, y = u + 1, v + 1
        yield edits


def terminated(data):
    return data + (b"\n" if data and not data.endswith(b"\n") else b"")


def conflict(b, l, r):
    return (b"<<<<<<< LEFT\n" + terminated(l) + b"||||||| BASE\n" + terminated(b)
            + b"=======\n" + terminated(r) + b">>>>>>> RIGHT\n")


def oracle(base, left_edits, right_edits):
    # A line occupies an odd position and an insertion gap an even one.
    # Connected components of intersecting edit intervals form conflict candidates.
    intervals = []
    for side, edits in enumerate([left_edits, right_edits]):
        for x, u, new in edits:
            lo, hi = (2*x, 2*x) if x == u else (2*x+1, 2*u-1)
            intervals.append((lo, hi, side, x, u, new))
    groups = []
    end = -1
    for edit in sorted(intervals):
        if edit[0] > end:
            groups.append([])
        groups[-1].append(edit)
        end = max(end, edit[1])

    pos, conflicts, output = 0, False, b""
    for group in groups:
        start, stop = min(e[3] for e in group), max(e[4] for e in group)
        output += b"".join(base[pos:start])
        original = b"".join(base[start:stop])
        values = []
        for side in range(2):
            cursor, parts = start, []
            for _, _, who, x, u, new in group:
                if who == side:
                    parts.extend(base[cursor:x])
                    parts.extend(new)
                    cursor = u
            values.append(b"".join(parts + list(base[cursor:stop])))
        l, r = values
        if l == r or r == original:
            output += l
        elif l == original:
            output += r
        else:
            conflicts = True
            output = terminated(output) + conflict(original, l, r)
        pos = stop
    return int(conflicts), output + b"".join(base[pos:])


with tempfile.TemporaryDirectory(prefix="spark-merge-") as tmp:
    root = Path(tmp)
    paths = [root / name for name in ("base", "left", "right")]

    def invoke(args, **other):
        return subprocess.run([BIN, *args], cwd=root, capture_output=True, **other)

    def merge(b, l, r):
        for path, data in zip(paths, (b, l, r)):
            path.write_bytes(data)
        p = invoke(paths)
        checks.ok(p.returncode in (0, 1) and not p.stderr, (p.returncode, p.stderr))
        checks.ok(tuple(p.read_bytes() for p in paths) == (b, l, r), "input modified")
        return p.returncode, p.stdout

    for b, l, r, expected in [
        (b"A\nB\nC\n", b"A\nC\n", b"A\nB\nX\nC\n", (0, b"A\nX\nC\n")),
        (b"A\nB\nC\n", b"A\nC\n", b"A\nX\nC\n",
         (1, b"A\n" + conflict(b"B\n", b"", b"X\n") + b"C\n")),
        (b"A\nB\nC\n", b"A\nL\nB\nC\n", b"A\nR\nB\nC\n",
         (1, b"A\n" + conflict(b"", b"L\n", b"R\n") + b"B\nC\n")),
        (b"A\nB\n", b"both\nA\nL\n", b"both\nA\nB\n", (0, b"both\nA\nL\n")),
        (b"costarring\nliquid\n", b"liquid\n", b"costarring\nother\n", (0, b"other\n")),
        (b"a\r\n\xff\nno LF", b"l\r\n\xff\nno LF", b"a\r\n\xff\nr", (0, b"l\r\n\xff\nr")),
        (b"", b"l", b"r", (1, conflict(b"", b"l", b"r"))),
    ]:
        checks.ok(merge(b, l, r) == expected, (b, l, r, expected))

    samples = [b"", b"x", b"x\n", b"\n", b"x\ny\n", b"x\nx\n", b"y\nx\n"]
    rng = random.Random(941)
    triples = list(product(samples, repeat=3))
    triples += [tuple(b"".join(rng.choice([b"a\n", b"b\n", b"c\n", b"\n"])
                                for _ in range(rng.randrange(7))) for _ in range(3))
                for _ in range(125)]
    for b, l, r in triples:
        got = merge(b, l, r)
        if l == r or r == b:
            checks.ok(got == (0, l), (b, l, r, got))
        elif l == b:
            checks.ok(got == (0, r), (b, l, r, got))
        else:
            base = lines(b)
            expected = {oracle(base, a, z) for a, z in product(
                alternatives(base, lines(l)), alternatives(base, lines(r)))}
            checks.ok(got in expected, (b, l, r, got, expected))

    if "checks" not in Path(BIN).parts:
        # Both pairwise diffs exceed the 64-edit Myers search.
        before = b"".join(f"before{i}\n".encode() for i in range(40))
        after = b"".join(f"after{i}\n".encode() for i in range(40))
        anchor = b"anchor\n"
        checks.ok(merge(before + anchor + after, b"L\n" * 40 + anchor + after,
                        before + anchor + b"R\n" * 40) ==
                  (0, b"L\n" * 40 + anchor + b"R\n" * 40), "Hirschberg merge")
        dense = b"x\n" * 300_000
        checks.ok(merge(dense, b"L\n" + dense, dense + b"R\n") ==
                  (0, b"L\n" + dense + b"R\n"), "newline-dense files on the default stack")

    for b, l, r in [
        (b"a\nb\nc\n", b"L\nb\nc\n", b"a\nb\nR\n"),
        (b"a\nb\nc\n", b"a\nL\nc\n", b"a\nR\nc\n"),
        (b"a\n", b"a\nL\n", b"a\nR\n"),
    ]:
        got = merge(b, l, r)
        ref = subprocess.run(["git", "merge-file", "-p", "--diff3", "-L", "LEFT",
                              "-L", "BASE", "-L", "RIGHT", paths[1], paths[0], paths[2]],
                             capture_output=True)
        checks.ok(got == (ref.returncode, ref.stdout), (got, ref))

    paths[0].write_bytes(b"A\n")
    paths[2].write_bytes(b"A\n")
    p = invoke([paths[0], "-", paths[2]], input=b"stdin\xff")
    checks.ok((p.returncode, p.stdout) == (0, b"stdin\xff"), p)
    (root / "-file").write_bytes(b"dash")
    p = invoke(["--", paths[0], "-file", paths[2]])
    checks.ok((p.returncode, p.stdout) == (0, b"dash"), p)
    for args in ([], ["--unknown"], ["-", "-", paths[2]], [paths[0], root / "missing", paths[2]]):
        p = invoke(args)
        checks.ok(p.returncode == 2 and p.stderr and not p.stdout, (args, p))
    p = invoke([paths[0], "-", paths[2]], input=b"\x00")
    checks.ok(p.returncode == 2 and not p.stdout, p)
    if Path("/dev/full").exists():
        with open("/dev/full", "wb") as full:
            p = subprocess.run([BIN, paths[0], paths[0], paths[2]], stdout=full,
                               stderr=subprocess.PIPE)
        checks.ok(p.returncode == 2 and b"stdout" in p.stderr, p)
    p = invoke(["--help"])
    checks.ok(p.returncode == 0 and b"BASE LEFT RIGHT" in p.stdout, p)

checks.passed("merge checks (edit-overlap oracle and git merge-file)")

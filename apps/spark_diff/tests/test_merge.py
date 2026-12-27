"""Exercise the byte CLI, GNU Git, and an independent edit-overlap oracle."""
from functools import lru_cache
from itertools import product
from pathlib import Path
import os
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


def alignments(base, side):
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

    return matches(0, 0)


def alternatives(base, side):
    for pairs in alignments(base, side):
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


def regions(base, left, right):
    # Intersect the actual pairs on every shortest path. Keep the global
    # alignment semantics even if two slices happen to be identical.
    if len({base, left, right}) < 3:
        return b""

    def forced(side):
        return dict(set.intersection(*map(set, alignments(base, side))))

    l, r = forced(left), forced(right)
    anchors = [(i, l[i], r[i]) for i in sorted(l.keys() & r.keys())]
    x = y = z = 0
    result = []
    for i, j, k in anchors + [(len(base), len(left), len(right))]:
        b = base[x:i]
        outcomes = {oracle(b, a, c) for a, c in product(
            alternatives(b, left[y:j]), alternatives(b, right[z:k]))}
        clean = sum(status == 0 for status, _ in outcomes)
        labels = ["ambiguous"] if clean > 1 else []
        if len(outcomes) > clean:
            labels.append("conditional conflict" if clean else "inevitable conflict")
        if labels:
            result.append(f"region {len(result)+1} base {x} {i-x} left {y} {j-y} "
                          f"right {z} {k-z} {', '.join(labels)}\n")
        x, y, z = i+1, j+1, k+1
    return "".join(result).encode()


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
    if os.environ.get("MERGE_EXHAUSTIVE"):
        words = [b"".join(w) for n in range(4)
                 for w in product([b"a\n", b"b\n"], repeat=n)]
        triples += list(product(words, repeat=3))

    def analysis(*opts):
        p = invoke(["--analyze", *opts, *paths])
        checks.ok(p.returncode == 0 and not p.stderr, (opts, p))
        return p.stdout

    def explain(candidate, expected):
        p = invoke(["--explain", *paths, "-"], input=candidate)
        if candidate in expected:
            kind = b"clean" if expected[candidate] == 0 else b"conflict"
            checks.ok((p.returncode, p.stdout, p.stderr) ==
                      (0, b"explained " + kind + b"\n", b""), (candidate, expected, p))
        else:
            def common(other):
                return next((i for i, (x, y) in enumerate(zip(candidate, other)) if x != y),
                            min(len(candidate), len(other)))
            first = max(map(common, expected)) + 1
            checks.ok((p.returncode, p.stdout, p.stderr) ==
                      (1, f"impossible at byte {first}\n".encode(), b""), (candidate, expected, p))

    for b, l, r in triples:
        got = merge(b, l, r)
        report = analysis().splitlines()
        p = invoke(["--regions", *paths])
        checks.ok((p.returncode, p.stdout, p.stderr) ==
                  (0, regions(*map(lines, (b, l, r))), b""), (b, l, r, p))
        if len({b, l, r}) < 3:
            checks.ok(report == [b"unique", b"shortcut"], report)
        if l == r or r == b:
            checks.ok(got == (0, l), (b, l, r, got))
        elif l == b:
            checks.ok(got == (0, r), (b, l, r, got))
        else:
            base = lines(b)
            outcomes = [oracle(base, a, z) for a, z in product(
                alternatives(base, lines(l)), alternatives(base, lines(r)))]
            checks.ok(got in outcomes, (b, l, r, got, outcomes))
            clean = {data for status, data in outcomes if not status}
            conflicts = {data for status, data in outcomes if status}
            labels = []
            if len(clean) > 1:
                labels.append(b"ambiguous")
            if conflicts:
                labels.append(b"conditional conflict" if clean else b"inevitable conflict")
            checks.ok(report[0] == b", ".join(labels or [b"unique"]),
                      (b, l, r, report, outcomes))
            checks.ok(report[1] == f"alignments {len(outcomes)}".encode(), report)
            if clean:
                one = analysis("--witness=clean-1")
                checks.ok(one in clean, (one, clean))
                if len(clean) > 1:
                    two = analysis("--witness=clean-2")
                    checks.ok(two != one and two in clean, (one, two, clean))
            if conflicts:
                checks.ok(analysis("--witness=conflict") in conflicts, conflicts)
            if os.environ.get("MERGE_EXHAUSTIVE") or len(clean) > 1:
                expected = {v: k for k, v in outcomes}
                for candidate in expected:
                    explain(candidate, expected)
                explain(got[1] + b"!", expected)

    # Explanations include conflict markers, exact line endings and EOF.
    for b, l, r in [(b"X", b"A", b"B"), (b"x", b"x", b"y"),
                    (b"x", b"", b""), (b"", b"z\r\n", b"z\r\n")]:
        status, result = merge(b, l, r)
        for candidate in [result, result[:-1], result + b"!", b"!"]:
            explain(candidate, {result: status})

    # At least three clean outputs, including one missed by a two-example summary.
    merge(b"a\na\n#\nb\nb\n", b"a\n#\nb\n", b"a\nx\na\n#\nb\ny\nb\n")
    choices = {a + b"#\n" + b: 0 for a, b in product(
        [b"a\nx\n", b"x\na\n"], [b"b\ny\n", b"y\nb\n"])}
    for candidate in choices:
        explain(candidate, choices)
    for opt, target in zip(("--left-patch", "--right-patch"), paths[1:]):
        p = invoke(["--explain", opt, *paths, "-"], input=candidate)
        checks.ok(p.returncode == 0 and subprocess.check_output(
            [Path(BIN).with_name("spark-patch"), paths[0], "-"], input=p.stdout
        ) == target.read_bytes(), p)
        p = invoke(["--explain", opt, *paths, "-"], input=b"!")
        checks.ok(p.returncode == 1 and not p.stdout, p)
    p = invoke(["--explain", "--limit=1", *paths, "-"], input=b"")
    checks.ok(p.returncode == 2 and not p.stdout and b"limit" in p.stderr, p)


    for idx, values in enumerate([(b"a", b"x"), (b"b", b"y")], 1):
        a, x = [v + b"\n" for v in values]
        options = [f"--region={idx}", "--witness=clean-1"]
        one = invoke([*options, *paths])
        two = invoke([options[0], "--witness=clean-2", *paths])
        checks.ok({one.stdout, two.stdout} == {a+x, x+a}, (one, two))
        local = root / "slice"
        local.write_bytes(a * 2)
        for opt, target in [("--left-patch", a), ("--right-patch", a+x+a)]:
            p = invoke([*options, opt, *paths])
            checks.ok(p.returncode == 0 and subprocess.check_output(
                [Path(BIN).with_name("spark-patch"), local, "-"], input=p.stdout
            ) == target, p)
    for opts in [["--region=3", "--witness=clean-1"], ["--regions", "--limit=1"],
                 ["--region=0"], ["--region=1"], ["--regions", "--witness=conflict"]]:
        p = invoke([*opts, *paths])
        checks.ok(p.returncode == 2 and not p.stdout, p)

    # A forced conflict does not hide later choices. The first slice
    # has an empty base and both sides insert at the same gap.
    merge(b"#\nb\nb\n", b"A\n#\nb\n", b"B\n#\nb\ny\nb\n")
    checks.ok(invoke(["--regions", *paths]).stdout ==
              b"region 1 base 0 0 left 0 1 right 0 1 inevitable conflict\n"
              b"region 2 base 1 2 left 2 1 right 2 3 ambiguous\n")
    checks.ok(invoke(["--region=1", "--witness=conflict", *paths]).stdout ==
              conflict(b"", b"A\n", b"B\n"))

    # Each witness has two patches that individually reconstruct their sides.
    inc, double = b"X := X + 1;\n", b"X := 2 * X;\n"
    merge(inc * 2, inc, inc + double + inc)
    checks.ok(analysis().splitlines()[0] == b"ambiguous")
    outputs, deletions = set(), set()
    for option in ("--witness=clean-1", "--witness=clean-2"):
        outputs.add(analysis(option))
        for which, target in zip(("--left-patch", "--right-patch"), paths[1:]):
            patch = analysis(option, which)
            applied = subprocess.check_output([Path(BIN).with_name("spark-patch"),
                                               paths[0], "-"], input=patch)
            checks.ok(applied == target.read_bytes(), patch)
            if which == "--left-patch":
                deletions.add(patch)
    checks.ok(outputs == {inc + double, double + inc} and len(deletions) == 2)
    for opts in (["--analyze", "--limit=1"], ["--analyze", "--limit=4"],
                 ["--analyze", "--witness=conflict"], ["--witness=clean-1"],
                 ["--analyze", "--left-patch"], ["--analyze", "--limit=0"]):
        p = invoke([*opts, *paths])
        checks.ok(p.returncode == 2 and not p.stdout and p.stderr, (opts, p))

    # Independent duplicated lines create exponentially many paths that
    # repeatedly rejoin. All produce the same clean bytes.
    # Executable contracts recompute the reference grid on small inputs.
    n = 4 if "checks" in Path(BIN).parts else 50
    blocks = [f"line {i}\n".encode() for i in range(n)]
    base = b"".join(x * 2 for x in blocks)
    merge(base, b"".join(blocks), base + b"tail\n")
    report = analysis().splitlines()
    checks.ok(report[:2] == [b"unique", f"alignments {2**n}".encode()], report)
    checks.ok(int(report[2].split()[1]) < 1000, report)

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

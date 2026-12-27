"""Rank clean shortest merges. Read merge_history.py JSONL cases on stdin."""
import argparse
from bisect import bisect_left
from collections import Counter
from hashlib import sha256
from itertools import product
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import time

BIN = Path(__file__).resolve().parents[3] / "apps/spark_diff/bin"
POLICIES = ("first", "shared", "context", "syntax")


def run(tool, *args, data=None):
    p = subprocess.run([BIN / tool, *args], input=data, capture_output=True)
    if p.returncode not in (0, 1):
        raise ValueError(p.stderr)
    return p


def vertices(base, side, n, m):
    """Group possible keep pairs by their rank on a longest chain."""
    rows = run("spark-diff", "--all-lines", base, side).stdout.decode().splitlines()
    ranks = [[(0, 0, 0)]]
    tails = [0]
    assert len(rows) == n + 1
    for i, row in enumerate(rows[1:], 1):
        if " keep " not in row:
            continue
        ranges = row.split(" keep ")[1].split(" delete ")[0].split()
        for span in reversed(ranges):
            ends = span.split("-")
            for j in range(int(ends[-1]), int(ends[0])-1, -1):
                k = bisect_left(tails, j)
                if k == len(tails):
                    tails.append(j)
                    ranks.append([])
                else:
                    tails[k] = j
                ranks[k].append((i, j, k))
    assert 2 * (len(ranks)-1) + int(rows[0].split()[1]) == n + m
    ranks.append([(n+1, m+1, len(ranks))])
    return ranks


def depths(data, n):
    """Number of statements and declarations spanning each line break."""
    import libadalang as lal
    unit = lal.AnalysisContext().get_from_buffer("input.adb", data)
    if unit.diagnostics:
        raise ValueError(unit.diagnostics)
    depth = [0] * (n + 1)
    for node in unit.root.findall(lambda x: isinstance(x, (lal.Stmt, lal.BasicDecl))):
        span = node.sloc_range
        if span.start.line < span.end.line:
            depth[span.start.line] += 1
            depth[span.end.line] -= 1
    for i in range(1, len(depth)):
        depth[i] += depth[i-1]
    return depth


def choices(graph, cursor, gap):
    x, y, k = cursor
    if x > gap:
        return [cursor]
    return [p for p in graph[k+1] if p[0] > x and p[1] > y]


def move(prev, nxt, gap, base_depth, side_depth):
    """Return before/after positions, context bonus and syntax penalty."""
    x, y, _ = prev
    u, v, _ = nxt
    if x > gap:
        return ((v-1, v-1) if gap == u-1 else (None, None)), 0, 0
    if u == x+1 and v == y+1:
        return (y, y), int(x > 0 and u < len(base_depth)), 0
    cost = base_depth[x] + base_depth[u-1] + side_depth[y] + side_depth[v-1]
    return (y, v-1 if x == u-1 else y), 0, cost


def transition(files, depth, gap, state, i, j):
    left, right, last = state
    lp, lc, ls = move(left, i, gap, depth[0], depth[1])
    rp, rc, rs = move(right, j, gap, depth[0], depth[2])
    shared = 0
    output = b""
    for l, r in zip(lp, rp):
        end = gap, l, r
        if l is None or r is None or last == end:
            continue
        b, a, c = (b"".join(f[x:y]) for f, x, y in zip(files, last, end))
        if a == c:
            shared += len(a) if a != b else 0
            output += a
        elif b == a:
            output += c
        elif b == c:
            output += a
        else:
            return None
        last = end
    return (i, j, last), output, (0, shared, lc + rc, -ls - rs)


def rank(files, graphs, depth):
    """Keep the best prefix for each additive score at each product state."""
    origin = (0, 0, 0)
    current = {(origin, origin, origin): [(0, None)] * len(POLICIES)}
    for gap in range(len(files[0])+1):
        following = {}
        for state, best in current.items():
            options = [choices(g, p, gap) for g, p in zip(graphs, state)]
            for i, j in product(*options):
                edge = transition(files, depth, gap, state, i, j)
                if edge is None:
                    continue
                key, output, scores = edge
                at = following.setdefault(key, [None] * len(POLICIES))
                for k, (prior, path) in enumerate(best):
                    score = prior + scores[k]
                    if at[k] is None or score > at[k][0]:
                        at[k] = score, (path, output) if output else path
        current = following
    if not current:
        return {}
    final, = current.values()
    results = {}
    for name, (score, path) in zip(POLICIES, final):
        parts = []
        while path:
            path, output = path
            parts.append(output)
        results[name] = (score, b"".join(reversed(parts)))
    return results


def lines(data):
    # Split on LF only. Keep the distinction between terminated and partial lines.
    chunks = data.split(b"\n")
    return [s+b"\n" for s in chunks[:-1]] + ([chunks[-1]] if chunks[-1] else [])


def counts(data):
    return Counter(x.strip() for x in lines(data) if x.strip() and not x.lstrip().startswith(b"--"))


def measure(repo, event, paths):
    def blob(name):
        return subprocess.check_output(["git", "-C", repo, "cat-file", "blob", name])

    row = {k: event[k] for k in ("merge", "path", "blobs")}
    raw = [blob(name) for name in row["blobs"]]
    recorded = blob(row["merge"] + ":" + row["path"])
    for p, data in zip(paths, raw, strict=True):
        p.write_bytes(data)
    start = time.monotonic()
    ordinary = run("spark-merge", *paths)
    row["default_seconds"] = time.monotonic() - start
    start = time.monotonic()
    report = subprocess.run([BIN / "spark-merge", "--analyze", *paths], capture_output=True)
    row["analysis_seconds"] = time.monotonic() - start
    base, left, right = map(counts, raw)
    common = {x for x in left.keys() & right.keys() if min(left[x], right[x]) > base[x]}

    def metrics(data):
        extra = counts(data) - (base | left | right)
        return dict(digest=sha256(data).hexdigest(), match=data == recorded,
                    excess=sum(extra.values()), shared_excess=sum(extra[x] for x in common))

    row["default"] = metrics(ordinary.stdout) if ordinary.returncode == 0 else None
    row["recorded"] = metrics(recorded)
    if report.returncode:
        if b"unresolved" not in report.stderr:
            raise ValueError(report.stderr)
        row["error"] = report.stderr.decode().strip()
        return row
    label = report.stdout.splitlines()[0].decode()
    row["label"] = label
    row["strict"] = row["default"] if label == "unique" else None
    if label in ("unique", "inevitable conflict"):
        assert (row["default"] is None) == (label == "inevitable conflict")
        row.update(dict.fromkeys(POLICIES, row["default"]))
    elif label == "conditional conflict":
        clean = run("spark-merge", "--analyze", "--witness=clean-1", *paths)
        assert clean.returncode == 0
        row.update(dict.fromkeys(POLICIES, metrics(clean.stdout)))
    else:
        start = time.monotonic()
        files = list(map(lines, raw))
        graphs = [vertices(paths[0], p, len(files[0]), len(f))
                  for p, f in zip(paths[1:], files[1:])]
        depth = [depths(b, len(f)) for b, f in zip(raw, files)]
        results = rank(files, graphs, depth)
        row["rank_seconds"] = time.monotonic() - start
        assert results
        for data in {v for _, v in results.values()}:
            check = run("spark-merge", "--explain", *paths, "-", data=data)
            if check.returncode or check.stdout != b"explained clean\n":
                raise ValueError((row["path"], check.stdout))
        for name, (score, data) in results.items():
            row[name] = dict(metrics(data), score=score)
    return row


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("repo", type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as tmp:
        paths = [Path(tmp) / name for name in ("base", "left", "right")]
        for line in sys.stdin:
            print(json.dumps(measure(args.repo, json.loads(line), paths)), flush=True)

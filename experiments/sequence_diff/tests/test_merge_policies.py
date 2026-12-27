"""Compare the ranking recurrence with exhaustive scoring on tiny inputs."""
from itertools import combinations, product
from merge_policies import POLICIES, rank, transition


def graph(b, s):
    for n in range(min(len(b), len(s)), -1, -1):
        paths = []
        for x, y in product(combinations(range(len(b)), n), combinations(range(len(s)), n)):
            if all(b[i] == s[j] for i, j in zip(x, y)):
                pairs = [(i+1, j+1, k) for k, (i, j) in enumerate(zip(x, y), 1)]
                paths.append([(0, 0, 0), *pairs, (len(b)+1, len(s)+1, n+1)])
        if paths:
            return [sorted(set(layer)) for layer in zip(*paths)], paths


def exhaustive(files, paths, depth):
    expected = {name: set() for name in POLICIES}
    for l, r in product(*paths):
        state = l[0], r[0], (0, 0, 0)
        scores = [0] * len(POLICIES)
        output = b""
        for gap in range(len(files[0])+1):
            i, j = [next(p for p in path if p[0] > gap) for path in (l, r)]
            edge = transition(files, depth, gap, state, i, j)
            if edge is None:
                break
            state, part, costs = edge
            scores = [x+y for x, y in zip(scores, costs)]
            output += part
        else:
            for name, score in zip(POLICIES, scores):
                expected[name].add((score, output))
    return {k: {v for v in vs if v[0] == max(vs)[0]} for k, vs in expected.items() if vs}


words = [w for n in range(4) for w in product([b"a\n", b"b\n"], repeat=n)]
pairs = {(b, s): graph(b, s) for b, s in product(words, repeat=2)}
for files in product(words, repeat=3):
    graphs, paths = zip(*(pairs[files[0], side] for side in files[1:]))
    depth = [[0] + [i % 3 for i in range(1, len(f))] + [0] if f else [0] for f in files]
    got = rank(files, graphs, depth)
    expected = exhaustive(files, paths, depth)
    assert got.keys() == expected.keys(), files
    assert all(value in expected[key] for key, value in got.items()), (files, got, expected)

# Both parents insert one line after a kept pair. A joint insertion
# contributes its bytes once, two adjacent keeps contribute one per side.
files = [(b"a\n", b"b\n"), *((b"a\n", b"b\n", b"c\n"),) * 2]
graphs = [graph(files[0], s)[0] for s in files[1:]]
got = rank(files, graphs, [[0, 0, 0], [0, 0, 1, 0], [0, 0, 1, 0]])
assert got["shared"] == (2, b"a\nb\nc\n")
assert got["context"][0] == 2 and got["syntax"][0] == -2
print(f"PASS: {len(words)**3} triples and hand-scored insertion")

"""Compare shortest witnesses with explicit breadth-first reachability."""
from itertools import product
from pathlib import Path
import random
import subprocess
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "tools"))
import clitest

binary = clitest.binary("BMC_BIN", "bin/spark-bmc")
checks = clitest.Checks()
small = "--small" in sys.argv


def run(text, bound, valid=True):
    args = ["--external"] if "--external" in sys.argv else []
    p = subprocess.run([binary, *args, str(bound), "-"], input=text, capture_output=True,
                       text=True, timeout=10)
    checks.ok(p.returncode == (0 if valid else 1), (text, p))
    if not valid:
        checks.ok(p.stderr.startswith("spark-bmc:") and not p.stdout, p)
    return p.stdout.splitlines()


def check(inputs, latches, gates, bad, bound):
    count = inputs + len(latches) + len(gates)
    lines = [f"aag {count} {inputs} {len(latches)} 1 {len(gates)}"]
    lines.extend(str(2 * i) for i in range(1, inputs + 1))
    states = [()]
    for i, (nxt, init) in enumerate(latches, inputs + 1):
        reset = 2 * i if init is None else init
        lines.append(f"{2*i} {nxt} {reset}")
        states = [s + (v,) for s in states for v in ([0, 1] if init is None else [init])]
    lines.append(str(bad))
    for i, (a, b) in enumerate(gates, inputs + len(latches) + 1):
        lines.append(f"{2*i} {a} {b}")
    text = "\n".join(lines) + "\n"

    def step(state, data):
        bits = [0, *data, *state]

        def val(x):
            return bits[x // 2] ^ (x % 2)

        for a, b in gates:
            bits.append(val(a) & val(b))
        return val(bad), tuple(val(x) for x, _ in latches)

    frontier = set(states)
    answer = None
    for depth in range(bound + 1):
        edges = {step(s, data) for s in frontier for data in product(range(2), repeat=inputs)}
        if any(hit for hit, _ in edges):
            answer = depth
            break
        frontier = {nxt for _, nxt in edges}

    output = run(text, bound)
    if answer is None:
        checks.ok(output == [f"safe through {bound}"], (text, output))
        return
    checks.ok(output[0] == f"unsafe at {answer}" and len(output) == answer + 2, (text, output))
    for d, line in enumerate(output[1:]):
        label, index, a, b = line.split()
        data = tuple(map(int, a.removeprefix("inputs=")))
        state = tuple(map(int, b.removeprefix("latches=")))
        checks.ok((label, index) == ("frame", str(d)) and len(data) == inputs, output)
        checks.ok(state in states, (text, output))
        hit, nxt = step(state, data)
        checks.ok(hit == (d == answer), (text, output))
        states = [nxt]


for x in range(2):
    check(0, [], [], x, 2)
for nxt, init, bad in product(range(4), (0, 1, None), range(4)):
    check(0, [(nxt, init)], [], bad, 2)
check(1, [(2, 0)], [(4, 3)], 6, 1)
if not small:
    check(0, [(1, 0), (2, 0), (4, 0)], [], 6, 8)
    rng = random.Random(721)
    for _ in range(250):
        i, l, g = (rng.randrange(n) for n in (4, 5, 7))
        limit = 2 * (1 + i + l + g)
        check(i, [(rng.randrange(limit), rng.choice([0, 1, None])) for _ in range(l)],
              [(rng.randrange(2*j), rng.randrange(2*j)) for j in range(i+l+1, i+l+g+1)],
              rng.randrange(limit), rng.randrange(7))

checks.ok(run("aag 1 0 1 0 0 1\n2 3\n2\nl0 tick\nc\n", 1)[0] == "unsafe at 1")
for invalid in ("", "aig 0 0 0 1 0\n0", "aag 0 0 0 1 0\n2", "aag 1 0 1 1 0\n2 4\n0",
                "aag 1 0 1 1 0\n2 0 3\n0", "aag 1 0 0 1 1\n0\n2 2 0",
                "aag 0 0 0 1 0 0 1\n0\n1", "aag 0 0 0 2 0\n0\n1",
                "aag 2 1 0 1 0\n2\n2", "aag 1 1 0 1 0\n3\n1",
                "aag 0 0 0 1 0\n", "aag 900000000000 0 0 1 0\n0"):
    run(invalid, 0, False)
for bound in (-1, 65536, "1e3"):
    run("aag 0 0 0 1 0\n0\n", bound, False)
checks.passed("BMC oracle, trace and input checks")

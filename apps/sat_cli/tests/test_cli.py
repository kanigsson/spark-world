"""Compare both CLI solvers with Python truth tables and check every model."""

import itertools
from pathlib import Path
import random
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tools"))
import clitest

CLI = clitest.binary("SAT_BIN", ROOT / "apps/sat_cli/bin/spark-sat")
checks = clitest.Checks()


def run(data, *args):
    return subprocess.run([CLI, *args], input=data, capture_output=True,
                          text=True, timeout=10)


def satisfies(clauses, model):
    return all(any(model[abs(x) - 1] == (x > 0) for x in clause)
               for clause in clauses)


def check(n, clauses, data=None):
    if data is None:
        data = f"p cnf {n} {len(clauses)}\n" + "".join(
            " ".join(map(str, [*clause, 0])) + "\n" for clause in clauses)
    sat = any(satisfies(clauses, model)
              for model in itertools.product((False, True), repeat=n))
    modes = [("--external",)] if "--external" in sys.argv else [(), ("--reference",)]
    for args in modes:
        p = run(data, *args)
        checks.ok(not p.stderr and p.returncode == (10 if sat else 20), (data, p))
        if not sat:
            checks.ok(p.stdout == "s UNSATISFIABLE\n", (data, p))
            continue
        status, *lines = p.stdout.splitlines()
        checks.ok(status == "s SATISFIABLE" and lines
                  and all(line.startswith("v ") for line in lines), (data, p))
        values = [int(t) for line in lines for t in line.split()[1:]]
        checks.ok(list(map(abs, values)) == [*range(1, n + 1), 0], (data, p))
        checks.ok(satisfies(clauses, [x > 0 for x in values[:-1]]), (data, p))


def formulas():
    # All subsets of the nine clauses in which each variable is absent,
    # positive or negative, including the empty clause.
    clauses = [tuple(x for x in row if x)
               for row in itertools.product((0, 1, -1), (0, 2, -2))]
    for mask in range(1 << len(clauses)):
        check(2, [c for i, c in enumerate(clauses) if mask & (1 << i)])

    rng = random.Random(20261212)
    for n in range(1, 8):
        literals = [sign * i for i in range(1, n + 1) for sign in (-1, 1)]
        for _ in range(12):
            check(n, [rng.choices(literals, k=rng.randint(1, 5))
                      for _ in range(rng.randint(1, 5 * n))])


def protocol():
    check(0, [], "p cnf 0 0")
    check(0, [[], []], "p cnf 0 2\n0 0")
    check(4, [[-1, 2], [1], [-2]],
          "c before\r\np\tcnf 4 3\r\n -1\n 2 0 1 0\n\tc after\n-2 0")
    check(5, [[3, 3], [3, 3], [-3, 3]])
    check(1, [[-1]], "p cnf 1 1\r-01 0\rc done")

    for data in [
        "", "c comment", "1 0", "p cnf 1", "p sat 1 0", "p cnf -1 0",
        "p cnf 1 1 1 0", "p cnf 1 0\np cnf 1 0", "p cnf 0 1\n1 0",
        "p cnf 1 1\n-2 0", "p cnf 1 1\n1", "p cnf 1 0\n0", "p cnf 1 2\n0",
        "p cnf 1 1\n+1 0", "p cnf 1 1\n-0", "p cnf 1 1\n1-1 0",
        "p cnf 1 1\n1\x000", "p cnf 1 1\n0 c extra", "p cnf 1 1\n0\n1",
        "p cnf 9999999999999999999999999 0", "p cnf 1 1\n-99999999999999999999 0",
    ]:
        p = run(data)
        checks.ok(p.returncode == 1 and not p.stdout and "DIMACS" in p.stderr,
                  (data, p))

    data = "p cnf 1 1\n-1 0\n"
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / "with spaces.cnf"
        for args in ((path,), ("--bad",), ("-", "-")):
            p = run(data, *args)
            checks.ok(p.returncode == 1 and p.stderr and not p.stdout, p)
        path.write_text(data)
        for p in (run("", path), run(data, "-")):
            checks.ok(p.returncode == 10 and p.stdout == "s SATISFIABLE\nv -1 0\n", p)
    p = run("", "--help")
    checks.ok(p.returncode == 0 and "usage:" in p.stdout, p)


if __name__ == "__main__":
    protocol()
    formulas()
    checks.passed("SAT CLI checks")

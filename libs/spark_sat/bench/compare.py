"""Compare solve times and validate answers on identical generated DIMACS inputs."""
import argparse
from itertools import combinations
from pathlib import Path
import random
from statistics import median
import subprocess
import tempfile

DRIVER = Path(__file__).resolve().parents[1] / "obj/bench/compare_sat"


def oracle(clauses):
    """Independently classify the small random formulas by recursively trying both truth values."""
    if not clauses:
        return True
    shortest = min(clauses, key=len)
    if not shortest:
        return False
    x = next(iter(shortest))
    return any(oracle([c - {-l} if -l in c else c for c in clauses if l not in c])
               for l in (x, -x))


def cases():
    # Two-colour a cycle. Adjacent vertices must have different colours.
    for n in (1024, 1025):
        edges = [(x, x % n + 1) for x in range(1, n + 1)]
        yield f"cycle-{n}", n, edges + [(-x, -y) for x, y in edges], n % 2 == 0

    # Every pigeon needs a hole, no two may share one.
    for pigeons, holes in ((6, 6), (7, 6)):
        rows = [range(x * holes + 1, (x + 1) * holes + 1) for x in range(pigeons)]
        clauses = rows + [(-x, -y) for col in zip(*rows) for x, y in combinations(col, 2)]
        yield f"php-{pigeons}-{holes}", pigeons * holes, clauses, pigeons <= holes

    for seed in (0, 6):
        rng = random.Random(seed)
        clauses = [[x * rng.choice((-1, 1)) for x in rng.sample(range(1, 65), 3)]
                   for _ in range(272)]
        yield f"3sat-{seed}", 64, clauses, oracle(list(map(set, clauses)))


def measure(path, solver, n, clauses, expected, timeout):
    output = subprocess.check_output([DRIVER, solver, path], text=True, timeout=timeout)
    times, peak, model = output.splitlines()
    if expected:
        if len(model) != n or set(model) - {"0", "1"}:
            raise ValueError(f"{solver}: expected a total model, got {model}")
        for c in clauses:
            if not any((model[abs(x) - 1] == '1') == (x > 0) for x in c):
                raise ValueError(f"{solver}: model violates {c}")
    elif model != "UNSAT":
        raise ValueError(f"{solver}: expected UNSAT, got {model}")
    return [float(t) * 1000 for t in times.split()] + [int(peak.split()[1])]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repeats", type=int, default=5)
    parser.add_argument("--timeout", type=float, default=30)
    args = parser.parse_args()
    if args.repeats < 1 or args.timeout <= 0:
        parser.error("repeats and timeout must be positive")

    print("case variables clauses expected solver parse_ms setup_ms solve_ms peak_KiB")
    with tempfile.TemporaryDirectory() as tmp:
        for name, n, clauses, expected in cases():
            path = Path(tmp) / f"{name}.cnf"
            with path.open("w") as file:
                print("p cnf", n, len(clauses), file=file)
                for c in clauses:
                    print(*c, 0, file=file)
            solvers = ["spark", "adasat"]
            samples = {s: [] for s in solvers}
            for _ in range(args.repeats):
                for solver in solvers:
                    samples[solver].append(
                        measure(path, solver, n, clauses, expected, args.timeout))
                solvers.reverse()
            for solver, rows in samples.items():
                parse, setup, solve, peak = map(median, zip(*rows))
                print(name, n, len(clauses), "SAT" if expected else "UNSAT", solver,
                      f"{parse:.4f} {setup:.4f} {solve:.4f} {peak:.0f}", flush=True)


if __name__ == "__main__":
    main()

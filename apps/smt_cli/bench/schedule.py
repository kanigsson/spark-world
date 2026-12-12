"""Time complete SMT-LIB CLI runs on two-machine scheduling problems."""
import argparse
from itertools import combinations
from statistics import median

from solvers import SOLVERS, run


def schedule(jobs, deadline):
    lines = ["(set-logic QF_IDL)"]
    for i, duration in enumerate(jobs):
        lines += [f"(declare-const a{i} Int)", f"(declare-const b{i} Int)",
                  f"(assert (>= a{i} 0))", f"(assert (<= b{i} {deadline - 1}))",
                  f"(assert (<= (- a{i} b{i}) (- {duration})))"]
    # Each job runs on A then B. On either machine, either job may go first.
    for machine, durations in (("a", jobs), ("b", [1] * len(jobs))):
        for i, j in combinations(range(len(jobs)), 2):
            x, y = f"{machine}{i}", f"{machine}{j}"
            lines.append(f"(assert (or (<= (- {x} {y}) (- {durations[i]})) "
                         f"(<= (- {y} {x}) (- {durations[j]}))))")
    return "\n".join([*lines, "(check-sat)", ""])


def cases(sizes):
    for n in sizes:
        jobs = [1 + i % 3 for i in range(n)]
        # Machine A needs sum(jobs). Its last job still needs one time unit
        # on B. Running every B stage immediately after its A stage attains it.
        optimum = sum(jobs) + 1
        for deadline in (optimum, optimum - 1):
            yield n, deadline, schedule(jobs, deadline), "sat" if deadline == optimum else "unsat"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--jobs", type=int, nargs="+", default=[1, 3, 4, 5])
    parser.add_argument("--repeats", type=int, default=3)
    parser.add_argument("--timeout", type=float, default=10)
    parser.add_argument("--include-lazy", action="store_true", help="also check only full candidates")
    args = parser.parse_args()
    solvers = [s for s in SOLVERS if s != "spark-lazy" or args.include_lazy]
    if min(args.jobs) < 1 or args.repeats < 1 or args.timeout <= 0:
        parser.error("jobs, repeats and timeout must be positive")
    print("jobs deadline expected", *(s + "_ms" for s in solvers), flush=True)
    for n, deadline, script, expected in cases(args.jobs):
        times = {s: [] for s in solvers}
        order = list(solvers)
        for _ in range(args.repeats):
            for solver in order:
                elapsed, _ = run(solver, script, expected, args.timeout)
                times[solver].append(elapsed)
            order = order[1:] + order[:1]
        print(n, deadline, expected, *(f"{median(t):.3f}" for t in times.values()), flush=True)


if __name__ == "__main__":
    main()

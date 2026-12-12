"""Time fresh Boolean solves of snapshots extracted from a name-resolution trace."""

import argparse
import json
from pathlib import Path
from statistics import median
import subprocess
import tempfile

DRIVER = Path(__file__).resolve().parents[1] / "obj/bench/compare_sat"


def batch(inputs, cases, solver, timeout):
    inputs.seek(0)
    result = subprocess.run([DRIVER, solver, "--batch"], stdin=inputs,
                            stdout=subprocess.PIPE, text=True, check=True,
                            timeout=timeout)
    lines = iter(result.stdout.splitlines())
    parse = setup = 0.0
    solves, matches = [], []
    for c, times, bits in zip(cases, lines, lines, strict=True):
        p, s, solve = (float(t) * 1000 for t in times.split())
        parse += p
        setup += s
        solves.append(solve)
        where = f"{solver}, call {c['call']} step {c['step']}"
        if len(bits) != c["n"] or set(bits) - {"0", "1"}:
            raise ValueError(f"{where}: expected a total model, got {bits}")
        for row in c["formula"]:
            if not any((bits[abs(x) - 1] == "1") == (x > 0) for x in row):
                raise ValueError(f"{where}: model violates {row}")
        original = bits[:c.get("original_n", c["n"])]
        matches.append([i for i, b in enumerate(original, 1) if b == "1"] == c["candidate"])
    return (parse, setup, sum(solves)), solves, matches


def replay(inputs, cases, args):
    order = ["spark", "adasat"]
    totals = {s: [] for s in order}
    samples = {s: [] for s in order}
    matched = {}
    for _ in range(args.repeats):
        for solver in order:
            total, times, matches = batch(inputs, cases, solver, args.timeout)
            totals[solver].append(total)
            samples[solver].append(times)
            if matched.setdefault(solver, matches) != matches:
                raise ValueError(f"{solver}: candidate matches changed between trials")
        order.reverse()

    print("solver parse_ms setup_ms solve_ms matches first_matches")
    for solver, trials in totals.items():
        first = [m for m, c in zip(matched[solver], cases) if c["step"] == 0]
        print(solver, *(f"{median(t):.4f}" for t in zip(*trials)),
              f"{sum(matched[solver])}/{len(cases)}", f"{sum(first)}/{len(first)}")

    if args.top:
        print("largest absolute solve gaps (median per snapshot)")
        print("call step variables clauses spark_us adasat_us")
        pairs = [(median(a), median(b)) for a, b in
                 zip(zip(*samples["spark"]), zip(*samples["adasat"]))]
        gaps = sorted(range(len(cases)), key=lambda i: abs(pairs[i][0] - pairs[i][1]),
                      reverse=True)
        for i in gaps[:args.top]:
            c = cases[i]
            print(c["call"], c["step"], c["n"], len(c["formula"]),
                  *(f"{t * 1000:.2f}" for t in pairs[i]))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("snapshots", type=Path)
    parser.add_argument("--repeats", type=int, default=5)
    parser.add_argument("--timeout", type=float, default=30, help="seconds per batch")
    parser.add_argument("--top", type=int, default=5, help="number of outliers to show")
    args = parser.parse_args()
    if args.repeats < 1 or args.timeout <= 0 or args.top < 0:
        parser.error("repeats and timeout must be positive, top must be nonnegative")

    snapshots = json.loads(args.snapshots.read_bytes())
    cases = [c for c in snapshots if c.get("original_n", c["n"]) > 1]
    if not cases:
        parser.error("no nontrivial snapshots")
    print(len(cases), "snapshots of", len({c["call"] for c in cases}), "calls,",
          len(snapshots) - len(cases), "trivial snapshots skipped,", args.repeats, "trials",
          flush=True)
    with tempfile.TemporaryFile(mode="w+") as inputs:
        for c in cases:
            print("p cnf", c["n"], len(c["formula"]), file=inputs)
            print(" ".join(" ".join(map(str, row)) + " 0" for row in c["formula"]),
                  file=inputs)
        replay(inputs, cases, args)


if __name__ == "__main__":
    main()

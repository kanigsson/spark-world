"""Fresh process timings. Run from libs/solver_io after make build."""
import argparse
from itertools import combinations
import os
from pathlib import Path
import re
from statistics import median
import subprocess
import sys
import tempfile
from time import perf_counter

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "apps/smt_cli/bench"))
from schedule import cases

SAT = ROOT / "apps/sat_cli/bin/spark-sat"
SMT = ROOT / "apps/smt_cli/bin/spark-smt"
BMC = ROOT / "apps/spark_bmc/bin/spark-bmc"


def pigeonhole(n, holes, uf):
    if uf:
        lines = ["(set-logic QF_UF)", "(declare-sort U 0)", "(declare-fun f (U) U)"]
        lines.extend(f"(declare-const h{i} U)" for i in range(holes))
        for i in range(n):
            lines.append(f"(declare-const x{i} U)")
            choices = " ".join(f"(= x{i} h{j})" for j in range(holes))
            lines.append(f"(assert (or {choices}))")
        for i, j in combinations(range(n), 2):
            lines.append(f"(assert (distinct (f x{i}) (f x{j})))")
        return "\n".join([*lines, "(check-sat)", ""])
    rows = [[1 + i * holes + k for k in range(holes)] for i in range(n)]
    cnf = rows + [[-rows[i][k], -rows[j][k]]
                  for k in range(holes) for i, j in combinations(range(n), 2)]
    return f"p cnf {n * holes} {len(cnf)}\n" + "".join(
        " ".join(map(str, row)) + " 0\n" for row in cnf)


def problems(queues):
    for holes in (6, 7, 8):
        for n in (holes, holes + 1):
            yield f"cnf-{n}/{holes}", SAT, [], pigeonhole(n, holes, False), n == holes
    for n, _, text, expected in cases([4, 6]):
        yield f"idl-{n}", SMT, [], text, expected == "sat"
    for holes in (3, 5):
        for n in (holes, holes + 1):
            yield f"uf-{n}/{holes}", SMT, [], pigeonhole(n, holes, True), n == holes
    for file in queues:
        for calls in (3, 6, 8):
            yield f"{file.parent.name}-{calls}", BMC, [str(calls-1)], file.read_text(), False


def run(command, text, limit, binary, positive):
    # Linux wait4 includes the largest descendant, not the sum of live RSS.
    with tempfile.TemporaryFile("w+") as inp, tempfile.TemporaryFile("w+") as out, \
            tempfile.TemporaryFile("w+") as err, tempfile.TemporaryDirectory() as cwd:
        inp.write(text)
        inp.seek(0)
        start = perf_counter()
        with subprocess.Popen(["timeout", str(limit), *command], stdin=inp, stdout=out,
                              stderr=err, cwd=cwd) as p:
            _, status, usage = os.wait4(p.pid, 0)
            p.returncode = os.waitstatus_to_exitcode(status)
        elapsed = 1000 * (perf_counter() - start)
        out.seek(0)
        err.seek(0)
        answer = out.readline().strip()
        log = err.read()
    if p.returncode == 124:
        return None
    expected = "sat" if positive else "unsat"
    code = 0
    if binary == SAT:
        expected = "s SATISFIABLE" if positive else "s UNSATISFIABLE"
        code = 10 if positive else 20
    elif binary == BMC:
        expected = "safe through " + command[-1]
    if p.returncode != code or answer != expected:
        raise ValueError((command, answer, p.returncode, log))
    stats = [re.findall(rf"{field}= *([0-9.]+)", log)
             for field in ("solve_ms", "check_s", "lemmas", "lrat", "bytes")]
    if "--external" in command:
        count = int(command[-1]) + 1 if binary == BMC else 1
        if any(len(values) != count for values in stats):
            raise ValueError(log)
    totals = [sum(map(float, values)) for values in stats]
    totals[1] *= 1000
    return elapsed, usage.ru_maxrss, *totals


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--queues", nargs="*", type=Path, default=[])
    parser.add_argument("--repeats", type=int, default=3)
    parser.add_argument("--timeout", type=float, default=5)
    args = parser.parse_args()
    os.environ["SPARK_PROVER_STATS"] = "1"
    os.environ["SPARK_PROVER"] = str(Path(__file__).with_name("spark-prover").resolve())
    print("case answer mode wall_ms max_KiB solve_ms check_ms lemmas LRAT_bytes reply_bytes")
    for name, binary, extra, text, sat in problems(args.queues):
        commands = {"internal": [binary, *extra], "checked": [binary, "--external", *extra]}
        if binary == SAT:
            commands["direct"] = [os.getenv("CADICAL", "cadical"), "--plain", "-q"]
        elif binary == SMT:
            commands["direct"] = [os.getenv("Z3", "z3"), "-in", "-smt2"]
        for mode, cmd in commands.items():
            results = []
            for _ in range(args.repeats):
                measurement = run(cmd, text, args.timeout, binary, sat)
                if measurement is None:
                    break
                results.append(measurement)
            print(name, "sat" if sat else "unsat", mode, end=" ")
            if len(results) != args.repeats:
                print("timeout", flush=True)
            else:
                wall, rss, solve, check, *rest = map(median, zip(*results))
                print(f"{wall:.3f} {rss:.0f} {solve:.3f} {check:.4f}",
                      *map(int, rest), flush=True)


if __name__ == "__main__":
    main()

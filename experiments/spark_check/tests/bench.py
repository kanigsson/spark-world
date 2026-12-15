"""Run each measurement through the public CLI in a fresh process."""

import csv
import itertools
import json
from pathlib import Path
import subprocess
import sys
import tempfile

from cases import CASES

HERE = Path(__file__).resolve().parents[1]


def commands():
    for size, calls in ((2, 3), (2, 6), (3, 3)):
        yield "queue", size, calls, None, None, None, None
    for size, fault in itertools.product((2, 3), ("wrong_index", "stale_value")):
        yield "queue", size, 6, None, None, fault, None
    for size in (3, 4):
        for target in (None, "Arena.Fragmented"):
            yield "allocator", size, 4, None, None, None, target
    for backend in ("shadow", "journal"):
        yield "store", None, 3, backend, "sync", None, None
    for backend, policy in itertools.product(("shadow", "journal"), ("sync", "fifo", "reorder")):
        yield "store", None, None, backend, policy, None, None
    for fault, policy, count in CASES:
        backend = "shadow" if fault in ("early_publish", "no_bank_flush") else "journal"
        yield "store", None, count, backend, policy, fault, None


def measure(row):
    name, size, calls, backend, policy, fault, target = row
    with tempfile.TemporaryDirectory() as work:
        out = Path(work) / "case"
        cmd = [sys.executable, "check.py", f"examples/{name}.toml", "--out", str(out)]
        if size:
            cmd += ["--capacity", str(size)]
        cmd += ["--calls", str(calls)] if calls else ["--arbitrary"]
        if backend:
            cmd += ["-XBACKEND=" + backend, "--policy", policy]
        if fault:
            cmd += ["--fault", fault]
            if backend and fault != "early_snapshot":
                cmd += ["--operations", "Put,Recover"]
        if target:
            cmd += ["--target", target]
        p = subprocess.run(cmd, cwd=HERE, capture_output=True, text=True)
        if p.returncode:
            print(" ".join(cmd[1:]), p.stdout, p.stderr, file=sys.stderr)
            return [*row, "incomplete"]
        result = json.loads((out / "result.json").read_text())
        return [
            *row,
            *[
                result[k]
                for k in (
                    "status",
                    "depth",
                    "state",
                    "inputs",
                    "gates",
                    "clauses",
                    "extraction_s",
                    "solve_s",
                )
            ],
            result["peak_KiB"],
            result["replay"],
        ]


if __name__ == "__main__":
    with (HERE / "obj/bench.csv").open("w") as output:
        writer = csv.writer(output, lineterminator="\n")
        writer.writerow(
            "example capacity calls backend policy fault target status depth state inputs gates clauses extraction_s solve_s peak_KiB replay".split()
        )
        failed = False
        for command in commands():
            result = measure(command)
            print(*result, flush=True)
            writer.writerow(result)
            output.flush()
            failed |= result[-1] == "incomplete"
        sys.exit(int(failed))

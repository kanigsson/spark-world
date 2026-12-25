#!/usr/bin/env python3
"""Measure heap allocations and both Ada stacks on x86-64 Linux."""

import argparse
import csv
from pathlib import Path
import subprocess
import sys

from bench import ROOT, SUITES, corpus


def measure(binary, workloads, writer):
    for name, mode, expr, data in workloads:
        hits = None
        for engine in ("runtime", "spark"):
            result = subprocess.check_output([binary, engine, mode, expr], input=data)
            lines = result.decode().splitlines()
            retained = None
            for expected, line in zip(("install", "search", "compile"), lines, strict=True):
                action, *numbers = line.split()
                stack, baseline, ss, ss_bytes, calls, heap_bytes, peak, live, obj, found = map(
                    int, numbers
                )
                if action != expected or baseline or not stack or peak > heap_bytes or live > peak:
                    raise RuntimeError(f"incomplete or contaminated probe for {name}, {engine}")
                if action == "install":
                    # A new Pattern_Matcher is counted in outstanding heap bytes.
                    # A definite Regexp occupies a separate global variable.
                    retained = live + (obj if mode in ("regular", "glob") else 0)
                else:
                    if live:
                        raise RuntimeError(f"{action} retained {live} bytes for {name}, {engine}")
                if action == "search":
                    if hits is not None and hits != found:
                        raise RuntimeError(f"match count differs for {name}")
                    hits = found
                # The separate temporary compilation frees its result.
                held = 0 if action == "compile" else retained
                writer.writerow([name, mode, engine, action, *numbers, held])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--corpus", type=Path)
    parser.add_argument("--binary", type=Path, default=ROOT / "bin/release/bench_storage")
    parser.add_argument("--suite", choices=SUITES, default="standard")
    args = parser.parse_args()
    writer = csv.writer(sys.stdout)
    writer.writerow(
        (
            "case mode engine action primary baseline secondary ss_requested calls heap_requested "
            "heap_peak heap_live obj_size sink retained"
        ).split()
    )
    workloads = SUITES[args.suite]
    measure(args.binary, workloads(*corpus(args.corpus)), writer)

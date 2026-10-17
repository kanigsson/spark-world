#!/usr/bin/env python3
"""Benchmark this decoder against the reference `brotli` CLI.

Each payload is compressed by the reference encoder, then decoded four ways:

  lib   one-shot library, in-process (bench_brotli), best of ITERS runs;
  str   streaming library, 64 KiB buffers, including Reset, best of ITERS;
  cli   bin/brotli -d, wall clock of the whole process, best of REPS runs;
  ref   the reference `brotli -d`, the same way.

Throughput is megabytes of output per second. `lib` against `ref` slightly
flatters the reference's competitor, since `ref` includes process start and
file I/O; on payloads of several megabytes that is a small share. `cli`
against `ref` is like for like. The reference library is not installed as a
development package here, so the CLI is the reference that can be measured.

The text payloads are this repository's sources at a fixed commit, so that
they do not drift as the repository grows.

Needs `brotli` on PATH.

With --library-only, omit CLI timings and compare streaming with one-shot.
Byte-for-byte validation is then the responsibility of `make test-diff`.

Usage: run_bench.py [--quick] [--library-only]
Environment: ITERS (default 10), REPS (default 5).
"""

from __future__ import annotations

import argparse
import os
import random
import shutil
import struct
import subprocess
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
PROJECT = HERE.parent
ROOT = PROJECT.parents[1]
WORK = HERE / "work"
LIB = HERE / "bench_brotli"
CLI = PROJECT / "bin" / "brotli"
REFERENCE = shutil.which("brotli")

ITERS = int(os.environ.get("ITERS", "10"))
REPS = int(os.environ.get("REPS", "5"))

#  The commit whose sources make the text payloads.
CORPUS_COMMIT = "9178b93"


def sources() -> bytes:
    names = subprocess.run(
        ["git", "-C", str(ROOT), "ls-tree", "-r", "--name-only", CORPUS_COMMIT],
        capture_output=True, text=True, check=True,
    ).stdout.split()
    keep = [n for n in names
            if n.endswith((".ads", ".adb", ".md", ".py"))
            and "dictionary_data" not in n]
    return b"".join(
        subprocess.run(["git", "-C", str(ROOT), "show", f"{CORPUS_COMMIT}:{n}"],
                       capture_output=True, check=True).stdout
        for n in keep)


def records(rng: random.Random, count: int) -> bytes:
    """Fixed-size little-endian records whose fields drift slowly, as a log
    or a table of measurements would: structured binary."""
    out = bytearray()
    t, v = 1_700_000_000, 5_000
    for k in range(count):
        t += rng.randint(1, 4)
        v = max(0, v + rng.randint(-20, 20))
        out += struct.pack("<IIHHI", t, k, v, rng.randrange(16), rng.getrandbits(12))
    return bytes(out)


def payloads(quick: bool):
    rng = random.Random(7932)
    text = sources()
    words = text.split()
    prose = b" ".join(rng.choice(words) for _ in range(len(text) // 8))
    binary = records(rng, 250_000)
    rnd = rng.randbytes(2_000_000)
    yield "sources q1", text, 1, 22
    yield "sources q5", text, 5, 22
    if not quick:
        yield "sources q9", text, 9, 22
    yield "sources q11", text, 11, 24
    yield "prose q5", prose, 5, 22
    if not quick:
        yield "prose q11", prose, 11, 24
        yield "records q5", binary, 5, 22
    yield "records q11", binary, 11, 24
    yield "zeros q5", bytes(16_000_000), 5, 22
    if not quick:
        yield "random q5", rnd, 5, 22


def best_wall(args: list[str]) -> float:
    best = float("inf")
    for _ in range(REPS):
        t0 = time.perf_counter()
        subprocess.run(args, check=True, capture_output=True)
        best = min(best, time.perf_counter() - t0)
    return best


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--quick", action="store_true")
    ap.add_argument("--library-only", action="store_true",
                    help="compare streaming and one-shot libraries without CLI timings")
    a = ap.parse_args()
    if REFERENCE is None:
        sys.exit("run_bench.py: needs the reference `brotli` CLI on PATH")
    WORK.mkdir(exist_ok=True)
    src, ours, theirs = WORK / "in.br", WORK / "out", WORK / "ref"

    columns = (f"{'stream/lib':>12}" if a.library_only else
               f"{'cli MB/s':>10}{'ref MB/s':>10}{'slowdown':>9}")
    print(f"{'payload':<14}{'in':>10}{'out':>11}"
          f"{'lib MB/s':>10}{'str MB/s':>10}{columns}")
    for label, data, q, w in payloads(a.quick):
        stream = subprocess.run(
            [REFERENCE, "-c", "-q", str(q), "-w", str(w)],
            input=data, capture_output=True, check=True).stdout
        src.write_bytes(stream)

        r = subprocess.run([str(LIB), str(src), str(len(data) + 64), str(ITERS)],
                           capture_output=True, text=True)
        if r.returncode != 0:
            print(f"{label}: library failed: {r.stdout}{r.stderr}")
            return 1
        assert int(r.stdout.split()[0]) == len(data), "one-shot output length"
        lib = float(r.stdout.split()[2])
        r = subprocess.run([str(LIB), str(src), str(len(data) + 64), str(ITERS), "stream"],
                           capture_output=True, text=True)
        if r.returncode != 0:
            print(f"{label}: streaming library failed: {r.stdout}{r.stderr}")
            return 1
        assert int(r.stdout.split()[0]) == len(data), "streaming output length"
        streaming = float(r.stdout.split()[2])

        if a.library_only:
            print(f"{label:<14}{len(stream):>10}{len(data):>11}"
                  f"{lib:>10.1f}{streaming:>10.1f}{streaming / lib:>11.1%}")
            continue

        cli_t = best_wall([str(CLI), "-d", str(src), str(ours)])
        ref_t = best_wall([REFERENCE, "-d", "-f", "-o", str(theirs), str(src)])
        if ours.read_bytes() != data or theirs.read_bytes() != data:
            print(f"{label}: output differs from the input")
            return 1
        mb = len(data) / 1e6
        print(f"{label:<14}{len(stream):>10}{len(data):>11}"
              f"{lib:>10.1f}{streaming:>10.1f}{mb / cli_t:>10.1f}{mb / ref_t:>10.1f}"
              f"{cli_t / ref_t:>9.2f}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

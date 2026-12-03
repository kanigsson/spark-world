"""Native release timings and process high-water RSS on Linux."""

import argparse
from pathlib import Path
import re
import resource
from statistics import median
import subprocess

ROOT = Path(__file__).resolve().parents[1]
METHODS = ("myers", "hirschberg", "patience", "histogram", "reference", "bit_vectors",
           "ukkonen", "needleman_wunsch", "smith_waterman")


def stack_limit():
    _, hard = resource.getrlimit(resource.RLIMIT_STACK)
    resource.setrlimit(resource.RLIMIT_STACK, (hard, hard))


def sample(method, size, runs, workload):
    output = subprocess.check_output(
        [ROOT / "bin/measure", method, str(size), str(runs), workload],
        preexec_fn=stack_limit, text=True,
    )
    times = dict((key, float(ms)) for key, ms in re.findall(r"^([^:\n]+):\s*([\d.]+) ms$", output, re.M))
    rss = int(re.search(r"VmHWM:\s*(\d+)", output)[1])
    return times["input construction"], times.get("pattern construction", 0), times["comparison"], rss


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--samples", type=int, default=5)
    parser.add_argument("--runs", type=int, default=12)
    parser.add_argument("--workload", choices=("near", "reverse"), action="append")
    args = parser.parse_args()
    print("workload method N input_ms pattern_ms compare_ms Mpairs/s peak_KiB", flush=True)
    for workload in args.workload or ("near", "reverse"):
        for method in METHODS:
            for size in (256, 1536):
                data = [sample(method, size, args.runs, workload) for _ in range(args.samples)]
                inp, prep, ms, rss = map(median, zip(*data))
                # One pair of input elements per position in these equal-length fixtures.
                print(f"{workload} {method} {size} {inp:.4f} {prep:.4f} {ms:.4f} {size/ms/1000:.3f} {rss:.0f}", flush=True)


if __name__ == "__main__":
    main()

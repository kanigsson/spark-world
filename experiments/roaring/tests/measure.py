"""Measure each sample in a fresh process, including both live bitmaps in RSS."""

import argparse
import re
import statistics
import subprocess


def sample(program, n, step):
    data = subprocess.check_output([program, str(n), str(step)], text=True)
    times = [float(re.search(rf"{label}:\s*([\d.]+) ms", data, re.I)[1])
             for label in ("construct", "encode", "decode", "lookup", "union",
                           "intersection", "difference", "symmetric_difference")]
    return times + [int(re.search(r"bytes\s+(\d+)", data)[1]), int(re.search(r"VmRSS:\s*(\d+)", data)[1]),
                    int(re.search(r"VmHWM:\s*(\d+)", data)[1])]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--reference", help="optional compiled CRoaring bench executable")
    parser.add_argument("--samples", type=int, default=7)
    args = parser.parse_args()
    print("program step build_ms Mvalues/s encode_MB/s decode_MB/s lookup_Mvalues/s union_ms intersection_ms difference_ms xor_ms wire_bytes built_KiB peak_KiB")
    for program in filter(None, ["bin/benchmark", args.reference]):
        for step in (1, 997):
            n = 200_000
            results = [sample(program, n, step) for _ in range(args.samples)]
            insert, enc, dec, lookup, union, inter, diff, xor, size, built, rss = map(statistics.median, zip(*results))
            print(f"{program} {step} {insert:.2f} {n/insert/1000:.2f} "
                  f"{size/enc/1000:.2f} {size/dec/1000:.2f} {n/lookup/1000:.2f} "
                  f"{union:.3f} {inter:.3f} {diff:.3f} {xor:.3f} {size} {built} {rss}")


if __name__ == "__main__":
    main()

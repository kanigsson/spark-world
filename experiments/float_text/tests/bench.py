"""Benchmark in-process conversion and collect each child process's peak RSS."""
import statistics
import subprocess
import time
from pathlib import Path

exe = Path(__file__).resolve().parents[1] / "bin" / "measure"


def midpoint_corpus(width):
    # Exact midpoints in [1, 2) and one decimal unit on either side.
    frac = 23 if width == "binary32" else 52
    unit = 5 ** (frac + 1) * 10
    lines = []
    for i in range(4096):
        m = 2**frac + (6364136223846793005 * i % 2**frac)
        c = (2 * m + 1) * unit + i % 3 - 1
        lines.append(("-" if i % 5 < 2 else "") + f"{c}e-{frac+2}")
    return "\n".join(lines) + "\n"


startup = []
for _ in range(31):
    start = time.perf_counter_ns()
    subprocess.run([exe, "binary64", "startup", "1"], check=True)
    startup.append((time.perf_counter_ns() - start) / 1e6)
print(f"process launch, elaboration and exit: {statistics.median(startup):.3f} ms median (31 runs)")
for width in ["binary32", "binary64"]:
    for mode in ["format", "parse", "midpoint-parse", "ref-format", "ref-parse"]:
        midpoints = mode == "midpoint-parse"
        runs = "1" if "ref" in mode or midpoints else "100"
        out = subprocess.check_output([exe, width, mode, runs], text=True,
                                      input=midpoint_corpus(width) if midpoints else None)
        row = dict(line.split() for line in out.splitlines())
        print(f"{width} {mode:10} {int(row['calls'])/float(row['seconds']):10,.0f} calls/s"
              f"  {float(row['cpu-seconds'])*1e9/int(row['calls']):.1f} CPU ns/call"
              f"  peak {row['peak-KiB']} KiB (initial {row['initial-KiB']})  first call {float(row['first-seconds'])*1e6:.1f} us"
              f"  corpus {float(row['corpus-seconds'])*1000:.2f} ms  checksum {row['checksum']}",
              flush=True)

"""Benchmark in-process conversion and collect each child process's peak RSS."""
import statistics
import subprocess
import time
from pathlib import Path

exe = Path(__file__).resolve().parents[1] / "bin" / "measure"
startup = []
for _ in range(31):
    start = time.perf_counter_ns()
    subprocess.run([exe, "binary64", "startup", "1"], check=True)
    startup.append((time.perf_counter_ns() - start) / 1e6)
print(f"process launch, elaboration and exit: {statistics.median(startup):.3f} ms median (31 runs)")
for width in ["binary32", "binary64"]:
    for mode in ["format", "parse", "ref-format", "ref-parse"]:
        out = subprocess.check_output([exe, width, mode, "1" if "ref" in mode else "100"], text=True)
        row = dict(line.split() for line in out.splitlines())
        print(f"{width} {mode:10} {int(row['calls'])/float(row['seconds']):10,.0f} calls/s"
              f"  peak {row['peak-KiB']} KiB (initial {row['initial-KiB']})  first call {float(row['first-seconds'])*1e6:.1f} us"
              f"  corpus {float(row['corpus-seconds'])*1000:.2f} ms  checksum {row['checksum']}",
              flush=True)

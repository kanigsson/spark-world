"""Benchmark in-process conversion and collect each child process's peak RSS."""
import subprocess
from pathlib import Path

exe = Path(__file__).resolve().parents[1] / "bin" / "measure"
for width in ["binary32", "binary64"]:
    for mode in ["format", "parse", "ref-format", "ref-parse"]:
        out = subprocess.check_output([exe, width, mode, "1" if "ref" in mode else "100"], text=True)
        row = dict(line.split() for line in out.splitlines())
        print(f"{width} {mode:10} {int(row['calls'])/float(row['seconds']):10,.0f} calls/s"
              f"  peak {row['peak-KiB']} KiB (initial {row['initial-KiB']})  first call {float(row['first-seconds'])*1e6:.1f} us"
              f"  corpus {float(row['corpus-seconds'])*1000:.2f} ms  checksum {row['checksum']}",
              flush=True)

"""Build the comparison driver against the exact measured upstream sources."""

import argparse
import hashlib
import os
from pathlib import Path
import shutil
import subprocess

from compare import ROOT

parser = argparse.ArgumentParser()
parser.add_argument(
    "--zig-std", type=Path, required=True, help="PR snapshot's lib/std/fmt directory"
)
parser.add_argument(
    "--zig-zmij", type=Path, required=True, help="zig-fp's third_party/zmij.zig"
)
parser.add_argument("--zmij", type=Path, required=True, help="vitaut/zmij checkout")
args = parser.parse_args()
obj = ROOT / "obj/comparison_external"
obj.mkdir(parents=True, exist_ok=True)


def checked(path, digest):
    if hashlib.sha256(path.read_bytes()).hexdigest() != digest:
        raise SystemExit(f"Unexpected source revision: {path}")
    return path.resolve()


for name, digest in {
    "fp.zig": "84f5a0c19cd6cb599ae0a2c763d1ee4432d3520aa38dfe2064ea53e353bf3cbb",
    "fp_bigint.zig": "9b3d7a826a29cf8c0897eeedf2639a8426ec56caa3fc9c42cc54b6498f939a34",
    "pow10_f64.zig": "44404207341f53e9c12bbd0ec584b1d467d50955fa9ca2e5fa4fc2e1ed41f66f",
    "pow10_f128.zig": "205e367005de03053cf2ca9497c4dca5afa5032383c1792e5dcc910eacf46738",
}.items():
    shutil.copy(checked(args.zig_std / name, digest), obj / name)
shutil.copy(
    checked(
        args.zig_zmij,
        "04232de232ed0ee3be13909b04318971410a64bb4cad31afe566529a7ca43ec3",
    ),
    obj / "zmij.zig",
)
shutil.copy(ROOT / "comparison/zig_adapter.zig", obj)
subprocess.run(
    [
        os.getenv("ZIG", "zig"),
        "build-obj",
        "-O",
        "ReleaseFast",
        "-mcpu=baseline",
        "-fPIC",
        "-femit-bin=zigfp.o",
        "zig_adapter.zig",
    ],
    cwd=obj,
    check=True,
)
for name, digest in {
    "zmij.cc": "baf552a7834f2ea6b7a2ecd9d24e603191058f57aa763bd4daa1aa2f6fa805f4",
    "zmij.h": "76f903b32c6c89d26df97cf23b24e35e6f55ca18cd9048ed95d82a5187bda14b",
    "zmij-to-chars.h": "7064a31531d4ecbe4c5f24b6f3f50dedc02b08265fe688cd3cf07e49cea1ad6e",
}.items():
    checked(args.zmij / name, digest)
for src, out in [
    (args.zmij / "zmij.cc", "zmij.o"),
    (ROOT / "comparison/zmij_adapter.cpp", "adapter.o"),
]:
    subprocess.run(
        [
            os.getenv("CXX", "g++"),
            "-std=c++20",
            "-O2",
            "-I",
            args.zmij,
            "-c",
            src,
            "-o",
            obj / out,
        ],
        check=True,
    )
subprocess.run(["make", "bin/oracle"], cwd=ROOT, check=True)
# Force relinking even if only an externally compiled object changed.
subprocess.run(
    [
        os.getenv("GPRBUILD", "gprbuild"),
        "-f",
        "-p",
        "-P",
        "compare.gpr",
        "-largs",
        obj / "zigfp.o",
        obj / "adapter.o",
        obj / "zmij.o",
        "-lstdc++",
    ],
    cwd=ROOT,
    check=True,
)

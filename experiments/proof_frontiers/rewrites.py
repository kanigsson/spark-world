"""Build, test and time each generated rewrite under the same native compiler."""

import hashlib
import os
from pathlib import Path
import subprocess

from count import ROOT, hashes, write_inputs

HERE = Path(__file__).resolve().parent


def native(out, variants, project, unit, operations, test_project):
    build = os.environ.get("GPRBUILD", "gprbuild")
    support = {
        str(p.relative_to(ROOT)): p.read_text()
        for p in [
            ROOT / "tools/testing/testing.gpr",
            *ROOT.glob("tools/testing/src/*.ad?"),
        ]
    }
    write_inputs(out, support)
    driver = {
        name: (HERE / name).read_text()
        for name in (test_project + ".gpr", f"tests_{project}/check_{unit}.adb")
    }
    runs = {}
    for name, files in variants.items():
        cwd = out / "experiments" / name
        write_inputs(cwd, {**files, **driver})
        cmd = [build, "-p", "-P" + test_project + ".gpr", "-j4"]
        with (cwd / "build.log").open("w") as log:
            subprocess.run(
                cmd, cwd=cwd, stdout=log, stderr=subprocess.STDOUT, check=True
            )
        tests = subprocess.check_output(
            [f"./obj/driver/check_{unit}"], cwd=cwd, text=True
        )
        entry = runs[name] = dict(
            command=cmd,
            tests=tests,
            sources=hashes(cwd, {**files, **driver}),
            assembly={},
            samples={op: [] for op in operations},
        )
        for op in entry["samples"]:
            symbol = unit + "__" + op.lower()
            asm = subprocess.check_output(
                ["objdump", "-d", "--disassemble=" + symbol, f"obj/{project}/{unit}.o"],
                cwd=cwd,
            )
            start = asm.index(("<" + symbol + ">:").encode())
            entry["assembly"][op] = hashlib.sha256(asm[start:]).hexdigest()
            (cwd / (op + ".asm")).write_bytes(asm)
    for i in range(5):
        for name in variants if i % 2 == 0 else reversed(variants):
            output = subprocess.check_output(
                [f"./obj/driver/check_{unit}", "bench"],
                cwd=out / "experiments" / name,
                text=True,
            )
            samples = runs[name]["samples"]
            for line in output.splitlines():
                op, ns = line.split()
                samples[op].append(float(ns))
            if any(len(v) != i + 1 for v in samples.values()):
                raise ValueError("incomplete benchmark")
    return dict(
        variants=runs,
        testing=hashes(out, support),
        compiler=subprocess.check_output(["gcc", "--version"], text=True),
        builder=subprocess.check_output([build, "--version"], text=True),
    )

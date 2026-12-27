"""Exercise a standalone GCC patch and its SPARK alternative with the same clients.

Run from the library root. Keep the original runtime files and build products
out of the checkout. The controlled before/after builds use identical flags.
"""

import argparse
import csv
import os
from pathlib import Path
import shutil
from statistics import median
import subprocess
import tempfile

TESTING = Path(__file__).resolve().parent / "src"
PROBE = TESTING.parent / "measure"
WRAP = ["malloc", "calloc", "realloc", "free", "system__secondary_stack__ss_allocate"]


def run(*args, cwd=None, success=True):
    cmd = [str(arg) for arg in args]
    result = subprocess.run(cmd, text=True, capture_output=True, cwd=cwd, timeout=180)
    if success and result.returncode != 0:
        raise RuntimeError(f"{' '.join(cmd)}\n{result.stdout}{result.stderr}")
    return result


def apply_patch(tmp, opt):
    source = tmp / "gcc/ada/libgnat"
    source.mkdir(parents=True)
    for ext in ("ads", "adb"):
        shutil.copy(opt.source / f"{opt.unit}.{ext}", source)
    [patch] = Path("patches").glob("*.patch")
    run("git", "apply", "--check", patch.resolve(), cwd=tmp)
    run("git", "apply", patch.resolve(), cwd=tmp)
    [regression] = (tmp / "gcc/testsuite/gnat.dg").glob("*.adb")
    return source, regression


def compile_variant(tmp, opt, fixed, regression, mode, name):
    directory = tmp / mode / name
    directory.mkdir(parents=True)
    flags = ["-gnat2022", "-g", "-fstack-usage"]
    flags += ["-O0", "-gnata"] if mode == "checks" else ["-O3"]
    if mode == "fast":
        flags.append("-gnatp")
    if name != "installed":
        source = {"control": opt.source, "fixed": fixed, "spark": Path("compat")}[name]
        if name == "spark":
            for unit in Path("src").glob("*.ad[bs]"):
                shutil.copy(unit, directory)
            for body in directory.glob("*.adb"):
                run("gnatmake", "-q", "-c", *flags, body.name, cwd=directory)
        for ext in ("ads", "adb"):
            shutil.copy(source / f"{opt.unit}.{ext}", directory)
        run(
            "gcc",
            "-c",
            *flags,
            "-gnatg",
            "-gnatyN",
            "-gnatws",
            f"{opt.unit}.adb",
            cwd=directory,
        )

    def build(main, *link_options):
        shutil.copy(main, directory)
        run(
            "gnatmake",
            "-q",
            *flags,
            f"-I{TESTING}",
            f"-I{PROBE}",
            main.name,
            "-largs",
            *link_options,
            f"-Wl,-Map={main.stem}.map",
            cwd=directory,
        )
        link = (directory / f"{main.stem}.map").read_text()
        local = f"./{opt.unit}.o" in link
        if local != (name != "installed"):
            raise RuntimeError(f"wrong runtime in {name} {main.stem}")
        return directory / main.stem

    # Never run deliberately failing cases with compiler checks suppressed.
    if mode != "fast" or name == "spark":
        for main in (regression, Path("tests") / f"test_{opt.suite}.adb"):
            result = run(build(main), cwd=directory, success=False)
            print(
                mode,
                name,
                main.stem,
                result.returncode,
                result.stdout.strip(),
                result.stderr.strip(),
                flush=True,
            )
            if name == "control" and main == regression:
                if not result.returncode or not any(
                    word in result.stderr
                    for word in ("CONSTRAINT_ERROR", "PROGRAM_ERROR")
                ):
                    raise RuntimeError("control did not reproduce the regression")
            if name in ("fixed", "spark") and result.returncode:
                raise RuntimeError(f"{name} failed {main.stem}")
    if opt.memory and mode != "checks":
        for src in ("stack_probe.c", "stack_switch.S"):
            run("gcc", "-O2", "-c", PROBE / src, cwd=directory)
        for src in Path("tests/measure").glob("*.ad[bs]"):
            if src.stem != f"storage_{opt.suite}":
                shutil.copy(src, directory)
        exe = build(
            Path("tests/measure") / f"storage_{opt.suite}.adb",
            "stack_probe.o",
            "stack_switch.o",
            *(f"-Wl,--wrap={symbol}" for symbol in WRAP),
        )
        return exe
    if opt.samples and mode != "checks":
        exe = build(Path("tests") / f"bench_{opt.suite}.adb")
        if opt.output:
            log = opt.output / f"{mode}-{name}.txt"
            with log.open("w") as f:
                f.write(run("size", exe.name, exe.stem + ".o", cwd=directory).stdout)
                for stack in sorted(directory.glob("*.su")):
                    f.write(stack.name + "\n" + stack.read_text())
                for line in (directory / f"{exe.stem}.map").read_text().splitlines():
                    if opt.unit in line or "spark_" in line:
                        print(line, file=f)
        return exe


def benchmark(exes, opt, mode):
    reference = {}
    results = {name: {} for name in exes}
    rows = []
    names = list(exes)
    for i in range(opt.samples + 1):
        # Rotate first position and reverse order. Sample zero warms up
        # and validates the workloads before collecting timing results.
        start = (max(0, i - 1) // 2) % len(names)
        order = names[start:] + names[:start]
        if i % 2:
            order.reverse()
        for name in order:
            seen = {}
            for line in run(exes[name]).stdout.splitlines():
                tag, count, checksum, seconds = line.split()
                if tag in seen or int(count) <= 0 or float(seconds) <= 0:
                    raise ValueError(line)
                seen[tag] = (count, checksum)
                if i:
                    results[name].setdefault(tag, []).append(
                        float(seconds) * 1e9 / int(count)
                    )
                    rows.append((i, name, tag, count, checksum, seconds))
            if not reference:
                reference = seen
            if seen != reference or not seen:
                raise RuntimeError(f"inconsistent {name} workloads or checksums")
    if opt.output:
        with (opt.output / f"{mode}.csv").open("w", newline="") as f:
            writer = csv.writer(f)
            writer.writerow(
                ("pair", "variant", "workload", "units", "checksum", "seconds")
            )
            writer.writerows(rows)
    print(mode, "median ns/unit", *names, "fixed/control", "spark/installed")
    for tag in reference:

        def delta(a, b):
            return median(
                x / y - 1 for x, y in zip(results[a][tag], results[b][tag], strict=True)
            )

        print(
            f"{tag:20}",
            *(f"{median(results[n][tag]):10.3f}" for n in names),
            f"{delta('fixed', 'control'):+8.2%}",
            f"{delta('spark', 'installed'):+8.2%}",
        )


def memory(exes, opt, mode):
    header = (
        "variant operation primary baseline secondary ss_requested calls heap_requested "
        "heap_peak heap_live obj_size sink"
    ).split()
    print(" ".join(header))
    rows = [header]
    reference = {}
    for name, exe in exes.items():
        seen = {}
        for line in run(exe).stdout.splitlines():
            tag, *fields = line.split()
            stack, base, _, _, _, requested, peak, live, _, result = map(int, fields)
            if base or not stack or live or peak > requested or tag in seen:
                raise RuntimeError(f"incomplete or contaminated probe: {name} {line}")
            seen[tag] = result
            print(name, line)
            rows.append([name, tag, *fields])
        if not reference:
            reference = seen
        if seen != reference or not seen:
            raise RuntimeError(f"inconsistent {name} workloads or checksums")
    if opt.output:
        with (opt.output / f"{mode}-memory.csv").open("w", newline="") as f:
            csv.writer(f).writerows(rows)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("unit", help="GNAT runtime base name, e.g. g-binsea")
    p.add_argument("suite", help="suffix of test_*.adb and bench_*.adb")
    p.add_argument(
        "--source",
        type=Path,
        default=Path(run("gcc", "-print-file-name=adainclude").stdout.strip()),
    )
    suite = p.add_mutually_exclusive_group()
    suite.add_argument("--samples", type=int, default=0)
    suite.add_argument(
        "--memory", action="store_true", help="x86-64 Linux stack and heap probe"
    )
    p.add_argument("--mode", action="append", choices=("release", "checks", "fast"))
    p.add_argument(
        "--output",
        type=Path,
        help="save raw timings, sizes, stack estimates and link evidence",
    )
    opt = p.parse_args()
    if opt.samples < 0:
        p.error("samples must be nonnegative")
    if opt.output:
        opt.output.mkdir(parents=True, exist_ok=True)
    print(run("gnatls", "--version").stdout.splitlines()[0], os.sched_getaffinity(0))
    with tempfile.TemporaryDirectory() as work:
        tmp = Path(work)
        fixed, regression = apply_patch(tmp, opt)
        for mode in opt.mode or ["checks", "release"]:
            exes = {
                n: compile_variant(tmp, opt, fixed, regression, mode, n)
                for n in ("installed", "control", "fixed", "spark")
            }
            if opt.samples and mode != "checks":
                benchmark(exes, opt, mode)
            if opt.memory and mode != "checks":
                memory(exes, opt, mode)


if __name__ == "__main__":
    main()

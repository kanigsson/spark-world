"""Check and time both GNAT runtime bodies in local build directories."""

import argparse
from itertools import product
from pathlib import Path
from statistics import median
import os
import shutil
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
PATCH = HERE / "gnat-regpat-lazy.patch"


def call(*args, cwd=None, **kw):
    return subprocess.run(args, cwd=cwd, text=True, capture_output=True, check=True, **kw).stdout


def build(tmp, source):
    target = tmp / "gcc/ada/libgnat"
    target.mkdir(parents=True)
    shutil.copy(source / "s-regpat.adb", target)
    call("git", "apply", "--check", PATCH, cwd=tmp)
    call("git", "apply", PATCH, cwd=tmp)
    dirs = {}
    for name, body in (("control", source), ("fixed", target)):
        d = dirs[name] = tmp / name
        d.mkdir()
        for f in (
            source / "s-regpat.ads",
            body / "s-regpat.adb",
            tmp / "gcc/testsuite/gnat.dg/regpat_lazy.adb",
            HERE / "bench_lazy.adb",
            HERE / "grid.adb",
        ):
            shutil.copy(f, d)
        call("gcc", "-c", "-gnatg", "-gnatws", "-gnatyN", "-O2", "-gnatp", "s-regpat.adb", cwd=d)
        for t in ("regpat_lazy", "bench_lazy", "grid"):
            call(
                "gnatmake",
                "-q",
                "-gnat2022",
                "-O2",
                t + ".adb",
                "-largs",
                "-Wl,-Map=" + t + ".map",
                cwd=d,
            )
            if "./s-regpat.o" not in (d / (t + ".map")).read_text():
                raise RuntimeError(f"{t} did not link the {name} runtime object")
        p = subprocess.run(["./regpat_lazy"], cwd=d, capture_output=True, text=True)
        print(name, "regression", p.returncode, p.stderr.strip(), flush=True)
        if name == "control":
            if not p.returncode or "PROGRAM_ERROR" not in p.stderr:
                raise RuntimeError("the control did not reproduce the original failure")
        elif p.returncode:
            raise RuntimeError("the regression test failed on the corrected runtime")
    return dirs


def grid(dirs):
    counts = {
        "{1}": (1, 1),
        "{1,2}": (1, 2),
        "{2,3}": (2, 3),
        "{0,2}": (0, 2),
        "*": (0, 6),
        "+": (1, 6),
        "?": (0, 1),
        "{2,}": (2, 6),
    }
    rows = []
    for atom, op, tail in product("ab.", counts, ("a", "b", "ba", "bb")):
        lo, hi = counts[op]
        for n in range(7):
            for chars in product("ab", repeat=n):
                text = "".join(chars)
                k = n - len(tail)
                want = (
                    lo <= k <= hi and text.endswith(tail) and (atom == "." or text[:k] == atom * k)
                )
                rows.append((f"^{atom}{op}?{tail}$", text, want))
    payload = "".join(f"{p}\n{x}\n" for p, x, w in rows)
    for name, d in dirs.items():
        lines = call("./grid", cwd=d, input=payload).splitlines()
        fp = fn = 0
        for (p, x, w), line in zip(rows, lines, strict=True):
            a, b, start, end = line.split()
            if a != b or a not in ("TRUE", "FALSE"):
                raise RuntimeError(f"inconsistent answers for {p!r} on {x!r}")
            hit = a == "TRUE"
            if (int(start), int(end)) != ((1, len(x)) if hit else (0, 0)):
                raise RuntimeError(f"inconsistent span for {p!r} on {x!r}")
            fp += hit and not w
            fn += not hit and w
        print(name, len(rows), "cases", fp, "false positives", fn, "false negatives")
        if name == "fixed" and (fp or fn):
            raise RuntimeError("the corrected runtime failed the matching grid")


def bench(dirs, n, raw):
    results = {k: {} for k in dirs}
    with open(raw, "w") as f:
        print("run variant workload loops hits seconds", file=f)
        for i in range(n):
            for key in list(dirs)[:: 1 if i % 2 == 0 else -1]:
                for line in call("./bench_lazy", cwd=dirs[key]).splitlines():
                    print(i, key, line, file=f, flush=True)
                    tag, count, hits, t = line.split()
                    results[key].setdefault(tag, []).append(float(t) * 1e9 / int(count))
    print("workload  control(ns)  fixed(ns)  median paired change")
    for tag, x in results["control"].items():
        y = results["fixed"][tag]
        print(
            f"{tag:17} {median(x):9.2f} {median(y):9.2f} "
            f"{median(b/a-1 for a,b in zip(x,y,strict=True)):+.2%}"
        )


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument(
        "--source", type=Path, default=Path(call("gcc", "-print-file-name=adainclude").strip())
    )
    p.add_argument("--samples", type=int, default=11)
    p.add_argument("--raw", default="timings.txt")
    opt = p.parse_args()
    if opt.samples < 0:
        p.error("samples must be nonnegative")
    print(call("gnatls", "--version").splitlines()[0], os.sched_getaffinity(0))
    try:
        with tempfile.TemporaryDirectory() as tmp:
            dirs = build(Path(tmp), opt.source.resolve())
            grid(dirs)
            if opt.samples:
                bench(dirs, opt.samples, opt.raw)
    except subprocess.CalledProcessError as e:
        print(e.stdout, e.stderr)
        raise

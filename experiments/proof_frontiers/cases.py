"""Replay three pairs of kernels compiled against one SPARK specification."""

from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import statistics
import subprocess
import sys

from count import ROOT, hashes, write_inputs
from search import frontier, outcome

sys.path.insert(0, str(ROOT / "tools"))
from research import gnat

HERE = Path(__file__).resolve().parent
BODIES = ("baseline", "alternative")
OPERATIONS = ("Distance", "LCP", "Places")
MODELS = ("Cost", "Common", "Length")
# Invariants, loop variants, intermediate assertions in each body.
GUIDANCE = {
    "baseline": {"Distance": (5, 0, 0), "LCP": (1, 0, 0), "Places": (1, 0, 0)},
    "alternative": {"Distance": (3, 0, 0), "LCP": (2, 1, 0), "Places": (1, 0, 0)},
}


def inspect(data, body):
    expected = {"Kernels"} | {"Kernels." + n for n in OPERATIONS + MODELS}
    names, checks = gnat.checked_unit(data, expected)
    for op in OPERATIONS + MODELS:
        rules = [c["rule"] for c in checks if names[c["entity"]] == "Kernels." + op]
        required = {"SUBPROGRAM_TERMINATION"}
        if op != "Common":
            required.add("VC_POSTCONDITION")
        if op in ("Length", "Cost"):
            required.add("VC_SUBPROGRAM_VARIANT")
        if required - set(rules):
            raise ValueError(f"{op} missing {required-set(rules)}")
        if op in OPERATIONS:
            inv, variant, asserts = GUIDANCE[body][op]
            for rule, count in (
                ("VC_LOOP_INVARIANT_INIT", inv),
                ("VC_LOOP_INVARIANT_PRESERV", inv),
                ("VC_LOOP_VARIANT", variant),
                ("VC_ASSERT", asserts),
            ):
                if rules.count(rule) != count:
                    raise ValueError(f"{op} expected {count} {rule}")
    return len(checks), gnat.unproved(names, checks)


def prove(folder, exe, files, body):
    write_inputs(folder, files)
    run = gnat.run_proof(
        folder,
        [
            exe,
            "-Pcases.gpr",
            "-XBODY=" + body,
            "-j3",
            "--prover=z3",
            "--steps=5000",
            "--timeout=10",
            "--counterexamples=off",
            "--report=statistics",
            "--output-header",
            "--checks-as-errors=on",
        ],
    )
    try:
        run["sources"] = hashes(folder, files)
        path = folder / "obj" / body / "gnatprove/kernels.spark"
        count, failures = inspect(json.loads(path.read_text()), body)
        if run["exit"] != int(bool(failures)):
            raise ValueError("exit status disagrees with report")
        status = "unproved" if failures else "pass"
        if any(f["reason"] == "time" for f in failures):
            status = "timeout"
        run.update(status=status, checks=count, failures=failures)
    except (KeyError, OSError, TypeError, ValueError) as e:
        run.update(status="error", detail=str(e))
    print(folder.name, run["status"], run.get("detail", ""), flush=True)
    return run


def measure(out, files):
    cwd = out / HERE.relative_to(ROOT)
    build = os.environ.get("GPRBUILD", "gprbuild")
    testing = ROOT / "tools/testing"
    support = {
        str(p.relative_to(ROOT)): p.read_text()
        for p in [testing / "testing.gpr", *testing.glob("src/*.ad?")]
    }
    write_inputs(out, support)
    sources = dict(files)
    for p in [HERE / "measure.gpr", *HERE.glob("tests/*.adb")]:
        sources[str(p.relative_to(HERE))] = p.read_text()
    write_inputs(cwd, sources)
    samples = {b: {op: [] for op in OPERATIONS} for b in BODIES}
    commands = []
    for body in BODIES:
        command = [build, "-p", "-Pmeasure.gpr", "-XBODY=" + body, "-j4"]
        commands.append(command)
        with (out / (body + ".log")).open("w") as log:
            subprocess.run(
                command, cwd=cwd, check=True, stdout=log, stderr=subprocess.STDOUT
            )
            subprocess.run(
                [f"./obj/tests-{body}/check_kernels"], cwd=cwd, check=True, stdout=log
            )
    for rep in range(5):
        for body in BODIES if rep % 2 == 0 else reversed(BODIES):
            output = subprocess.check_output(
                [f"./obj/tests-{body}/bench_kernels"], cwd=cwd, text=True
            )
            for line in output.splitlines():
                op, value = line.split()
                samples[body][op].append(float(value))
            if any(len(s) != rep + 1 for s in samples[body].values()):
                raise ValueError("missing or duplicate timing")
    return dict(
        samples=samples,
        commands=commands,
        sources=hashes(cwd, sources),
        testing=hashes(out, support),
        compiler=subprocess.check_output(["gcc", "--version"], text=True),
        builder=subprocess.check_output([build, "--version"], text=True),
    )


def replay(out, args, result):
    files = {
        str(p.relative_to(HERE)): p.read_text()
        for p in [HERE / "cases.gpr", *HERE.glob("cases/**/*.ad?")]
    }
    result.update(
        variants=BODIES,
        guidance=GUIDANCE,
        native=measure(out, files),
        tools={str(i): gnat.identify(t) for i, t in enumerate(args.provers, 1)},
        runs=[],
    )
    with ThreadPoolExecutor(args.workers) as pool:
        jobs = []
        for key, t in result["tools"].items():
            if "unsupported" in t:
                continue
            for rep in range(1, args.reps + 1):
                for b in BODIES:
                    f = pool.submit(prove, out / f"{key}-{b}-{rep}", t["exe"], files, b)
                    jobs.append((key, b, rep, f))
        for key, b, rep, f in jobs:
            result["runs"].append(dict(tool=key, variant=b, rep=rep, **f.result()))


def report(result):
    lines = [
        "# Paired kernels",
        "",
        "Each whole body must prove on every repetition.",
        "",
        "| GNATprove | Baseline | Alternative | Distance frontier | LCP frontier | Places frontier |",
        "|---|---|---|---|---|---|",
    ]
    samples = result["native"]["samples"]
    for key, t in result["tools"].items():
        if "unsupported" in t:
            lines.append(f"| {t['unsupported']} | — | — | — | — | — |")
            continue
        status = {
            b: outcome(
                [r for r in result["runs"] if r["tool"] == key and r["variant"] == b],
                result["options"]["reps"],
            )
            for b in BODIES
        }
        cells = [t["version"].splitlines()[0], *status.values()]
        for op in OPERATIONS:
            costs = {b: sum(result["guidance"][b][op]) for b in BODIES}
            times = {
                b: statistics.median(samples[b][op])
                for b in BODIES
                if status[b] == "pass"
            }
            cells.append(", ".join(frontier(times, costs)) or "—")
        lines.append("| " + " | ".join(cells) + " |")
    lines += [
        "",
        "| Operation | Body | Invariants | Loop variants | Assertions | Median ns/call |",
        "|---|---|---:|---:|---:|---:|",
    ]
    for op in OPERATIONS:
        for b in BODIES:
            counts = " | ".join(map(str, result["guidance"][b][op]))
            lines.append(
                f"| {op} | {b} | {counts} | {statistics.median(samples[b][op]):.2f} |"
            )
    return "\n".join(lines) + "\n"

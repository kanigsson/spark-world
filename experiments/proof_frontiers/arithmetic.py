"""Change one arithmetic expression at a time under a shared pair of contracts."""

from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
import os
from pathlib import Path
import statistics
import subprocess
import sys

from count import ROOT, hashes, write_inputs
from search import outcome

sys.path.insert(0, str(ROOT / "tools"))
from research import gnat, history

HERE = Path(__file__).resolve().parent
CONFIGS = [(bits, radix) for bits in (32, 64) for radix in (2, 10, 16)]
CHANGES = {
    "divide": ("Places", "Q / Radix / Radix", "Q / (Radix * Radix)"),
    "multiply": ("Scale", "Q * (Radix * Radix)", "Q * Radix * Radix"),
}
FORMS = ("reference", *CHANGES)


def generate():
    original = (HERE / "arithmetic/steps.adb").read_text()
    template = (HERE / "arithmetic/steps.ads").read_text()
    project = (HERE / "arithmetic.gpr").read_text()
    for bits, radix in CONFIGS:
        pairs = 1
        while radix ** (2 * pairs) < 2**bits:
            pairs += 1
        spec = (
            template.replace("Unsigned_64", f"Unsigned_{bits}")
            .replace("Radix : constant := 10;", f"Radix : constant := {radix};")
            .replace("Pairs : constant := 10;", f"Pairs : constant := {pairs};")
        )
        if not all(
            t in spec
            for t in (
                f"Unsigned_{bits}",
                f"Radix : constant := {radix};",
                f"Pairs : constant := {pairs};",
            )
        ):
            raise ValueError("unexpected arithmetic template")
        for form in FORMS:
            body = original
            if form in CHANGES:
                _, old, new = CHANGES[form]
                if original.count(old) != 1:
                    raise ValueError(f"expected one {old}")
                body = original.replace(old, new)
            yield f"u{bits}-r{radix}-{form}", {
                "arithmetic.gpr": project,
                "arithmetic/steps.ads": spec,
                "arithmetic/steps.adb": body,
            }


def inspect(data):
    names, checks = gnat.checked_unit(
        data, {"Steps", "Steps.Places", "Steps.Scale", "Steps.Length", "Steps.Shift"}
    )
    for op in ("Places", "Scale", "Length", "Shift"):
        rules = {c["rule"] for c in checks if names[c["entity"]] == "Steps." + op}
        required = {"SUBPROGRAM_TERMINATION"}
        if op != "Shift":
            required.add("VC_POSTCONDITION")
        if op in ("Length", "Shift"):
            required.add("VC_SUBPROGRAM_VARIANT")
        else:
            required.update(("VC_LOOP_INVARIANT_INIT", "VC_LOOP_INVARIANT_PRESERV"))
        if required - rules:
            raise ValueError(f"{op} missing {required-rules}")
    return len(checks), gnat.unproved(names, checks)


def classify(form, failures):
    if not failures:
        return "pass"
    if any(f["reason"] == "time" for f in failures):
        return "timeout"
    if form == "reference":
        return "unexpected"
    edited = "Steps." + CHANGES[form][0]
    if all(
        f["entity"] == edited
        and f["reason"] == "steps"
        and f["rule"]
        in ("VC_LOOP_INVARIANT_INIT", "VC_LOOP_INVARIANT_PRESERV", "VC_POSTCONDITION")
        for f in failures
    ):
        return "open"
    return "unexpected"


def prove(folder, tool, files, rep, form):
    write_inputs(folder, files)
    flags = [
        "-Parithmetic.gpr",
        "-j3",
        "--prover=z3,cvc5",
        "--steps=5000",
        "--timeout=10",
        "--counterexamples=off",
        "--checks-as-errors=on",
        "--report=statistics",
        "--output-header",
    ]

    def validate(run):
        run["sources"] = hashes(folder, files)
        data = json.loads((folder / "obj/arithmetic/gnatprove/steps.spark").read_text())
        count, failures = inspect(data)
        if run["exit"] != int(bool(failures)):
            raise ValueError("exit disagrees with checks")
        status = classify(form, failures)
        run.update(status=status, checks=count, failures=failures)

    run = history.measure(folder, tool, flags, rep, validate)
    print(folder.name, run["status"], run.get("detail", ""), flush=True)
    return run


def native(out, variants):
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
        for name in ("arith_tests.gpr", "tests_arithmetic/check_steps.adb")
    }
    runs = {}
    for name, files in variants.items():
        cwd = out / "experiments" / name
        write_inputs(cwd, {**files, **driver})
        cmd = [build, "-p", "-Parith_tests.gpr", "-j4"]
        with (cwd / "build.log").open("w") as log:
            subprocess.run(
                cmd, cwd=cwd, stdout=log, stderr=subprocess.STDOUT, check=True
            )
        tests = subprocess.check_output(
            ["./obj/driver/check_steps"], cwd=cwd, text=True
        )
        entry = runs[name] = dict(
            command=cmd,
            tests=tests,
            sources=hashes(cwd, {**files, **driver}),
            assembly={},
            samples={"Places": [], "Scale": []},
        )
        for op in entry["samples"]:
            symbol = "steps__" + op.lower()
            asm = subprocess.check_output(
                ["objdump", "-d", "--disassemble=" + symbol, "obj/arithmetic/steps.o"],
                cwd=cwd,
            )
            start = asm.index(("<" + symbol + ">:").encode())
            entry["assembly"][op] = hashlib.sha256(asm[start:]).hexdigest()
            (cwd / (op + ".asm")).write_bytes(asm)
    for i in range(5):
        for name in variants if i % 2 == 0 else reversed(variants):
            output = subprocess.check_output(
                ["./obj/driver/check_steps", "bench"],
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


def replay(out, args, result):
    variants = dict(generate())
    result.update(
        variants=list(variants),
        native=native(out, variants),
        tools=history.tools(args.provers),
        runs=[],
    )
    with ThreadPoolExecutor(args.workers) as pool:
        jobs = []
        for key, tool in result["tools"].items():
            if "unsupported" in tool:
                continue
            for rep in range(1, args.reps + 1):
                for name, files in variants.items():
                    task = pool.submit(
                        prove,
                        out / f"{key}-{name}-{rep}",
                        tool,
                        files,
                        rep,
                        name.split("-")[-1],
                    )
                    jobs.append((key, name, rep, task))
        for key, name, rep, task in jobs:
            result["runs"].append(
                dict(tool=key, variant=name, rep=rep, **task.result())
            )


def report(result):
    native = result["native"]["variants"]
    lines = [
        "# Arithmetic rewrites",
        "",
        "Each cell compares the reference with one edit. CPU seconds cover the whole package.",
        "",
        "| Type and base | Edit | Same code | Median ns/call | GNATprove | Proof | Median CPU s |",
        "|---|---|---|---|---|---|---|",
    ]
    for key, tool in result["tools"].items():
        if "unsupported" in tool:
            lines.append(f"| — | — | — | — | {tool['unsupported']} | unsupported | — |")
            continue
        version = tool["version"].splitlines()[0]
        for bits, radix in CONFIGS:
            prefix = f"u{bits}-r{radix}-"
            for change, (op, *_) in CHANGES.items():
                pair = [prefix + "reference", prefix + change]
                same = len({native[n]["assembly"][op] for n in pair}) == 1
                times = " → ".join(
                    f"{statistics.median(native[n]['samples'][op]):.2f}" for n in pair
                )
                states = []
                costs = []
                for n in pair:
                    runs = [
                        r
                        for r in result["runs"]
                        if r["tool"] == key and r["variant"] == n
                    ]
                    state = outcome(runs, result["options"]["reps"])
                    if state == "open":
                        state += " " + ", ".join(
                            sorted({f["entity"] for r in runs for f in r["failures"]})
                        )
                    states.append(state)
                    costs.append(
                        f"{statistics.median(r['cpu'] for r in runs):.2f}"
                        if runs and all("cpu" in r for r in runs)
                        else "—"
                    )
                lines.append(
                    f"| U{bits} base {radix} | {change} | {'yes' if same else 'no'} | {times} | {version} | {' → '.join(states)} | {' → '.join(costs)} |"
                )
    return "\n".join(lines) + "\n"

"""Vary one source choice in a fixed-width first-match search."""

from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
import statistics
import sys

from count import ROOT, hashes, write_inputs
from rewrites import native
from search import outcome

sys.path.insert(0, str(ROOT / "tools"))
from research import gnat, history

HERE = Path(__file__).resolve().parent
BOUND = "      Last  : constant Positive := From + (Width - 1);\n"
SLIDE = "      Field : constant String (1 .. Width) := S (From .. Last);\n"
PREFIX = "for all J in From .. From + (I - 1) => S (J) /= Item"
EDITS = {
    "inline": [(BOUND, ""), ("S (From .. Last)", "S (From .. From + (Width - 1))")],
    "branch": [
        (
            "return (if Hit = 0 then 0 else From + (Hit - 1));",
            """if Hit = 0 then
         return 0;
      else
         return From + (Hit - 1);
      end if;""",
        )
    ],
    "ordinary": [("is (A = B);", "is\n   begin\n      return A = B;\n   end Equal;")],
    "direct": [(BOUND + SLIDE, ""), ("Field (I)", "S (From + (I - 1))")],
    "exists": [(PREFIX, "not (for some J in From .. From + (I - 1) => S (J) = Item)")],
    "local": [(PREFIX, "for all J in 1 .. I => S (From + (J - 1)) /= Item")],
}


def generate():
    files = {
        p: (HERE / p).read_text()
        for p in ("forms.gpr", "forms/windows.ads", "forms/windows.adb")
    }
    yield "reference", files
    for name, replacements in EDITS.items():
        body = files["forms/windows.adb"]
        for old, new in replacements:
            if body.count(old) != 1:
                raise ValueError(f"expected exactly one {old!r}")
            body = body.replace(old, new)
        yield name, {**files, "forms/windows.adb": body}


def inspect(data, flow):
    names, checks = gnat.checked_unit(
        data, {"Windows", "Windows.Find", "Windows.Equal"}, flow
    )
    for op in ("Windows.Find", "Windows.Equal"):
        rules = [c["rule"] for c in checks if names[c["entity"]] == op]
        if "SUBPROGRAM_TERMINATION" not in rules:
            raise ValueError(f"missing termination for {op}")
        if op == "Windows.Find" and not flow:
            for rule in (
                "VC_POSTCONDITION",
                "VC_LOOP_INVARIANT_INIT",
                "VC_LOOP_INVARIANT_PRESERV",
            ):
                if rules.count(rule) != 1:
                    raise ValueError(f"expected one {rule}")
            if not {"VC_OVERFLOW_CHECK", "VC_INDEX_CHECK"} <= set(rules):
                raise ValueError("missing run-time checks")
    return len(checks), gnat.unproved(names, checks)


def classify(name, flow, failures):
    if not failures:
        return "pass"
    if (
        not flow
        and name != "reference"
        and all(
            f["entity"] == "Windows.Find"
            and f["rule"]
            in (
                "VC_POSTCONDITION",
                "VC_LOOP_INVARIANT_INIT",
                "VC_LOOP_INVARIANT_PRESERV",
            )
            and f["reason"] == "steps"
            for f in failures
        )
    ):
        return "open"
    return "timeout" if any(f["reason"] == "time" for f in failures) else "unexpected"


def trial(folder, tool, name, files, rep, profile):
    write_inputs(folder, files)
    flow = profile == "flow"
    flags = [
        "-Pforms.gpr",
        "-j2",
        "--checks-as-errors=on",
        "--report=statistics",
        "--output-header",
    ]
    flags += (
        ["--mode=flow"]
        if flow
        else ["--prover=z3", "--steps=5000", "--timeout=10", "--counterexamples=off"]
    )

    def validate(run):
        run["sources"] = hashes(folder, files)
        data = json.loads((folder / "obj/forms/gnatprove/windows.spark").read_text())
        count, failures = inspect(data, flow)
        if run["exit"] != int(bool(failures)):
            raise ValueError("exit disagrees with checks")
        run.update(
            status=classify(name, flow, failures), checks=count, failures=failures
        )

    run = history.measure(folder, tool, flags, rep, validate)
    print(folder.name, run["status"], run.get("detail", ""), flush=True)
    return run


def schedule(tools, variants, reps):
    # Interleave releases. Reverse the order on alternate repetitions.
    keys = [k for k, t in tools.items() if "unsupported" not in t]
    for rep in range(1, reps + 1):
        order = 1 if rep % 2 else -1
        for index, name in enumerate(list(variants)[::order]):
            offset = (index + rep - 1) % len(keys) if keys else 0
            for key in (keys[offset:] + keys[:offset])[::order]:
                for profile in ("flow", "proof")[::order]:
                    yield key, name, rep, profile


def replay(out, args, result):
    variants = dict(generate())
    result.update(
        variants=list(variants),
        native=native(out, variants, "forms", "windows", ("Find",), "form_tests"),
        tools=history.tools(args.provers),
        runs=[],
    )
    with ThreadPoolExecutor(args.workers) as pool:
        jobs = []
        for key, name, rep, profile in schedule(result["tools"], variants, args.reps):
            path = out / f"{key}-{name}-{profile}-{rep}"
            job = pool.submit(
                trial, path, result["tools"][key], name, variants[name], rep, profile
            )
            jobs.append((key, name, rep, profile, job))
        for key, name, rep, profile, job in jobs:
            result["runs"].append(
                dict(tool=key, variant=name, rep=rep, profile=profile, **job.result())
            )


def report(result):
    lines = [
        "# First-match rewrites",
        "",
        "| Body | Same Find code | Median ns/call |",
        "|---|---|---:|",
    ]
    variants = result["native"]["variants"]
    for name, v in variants.items():
        same = v["assembly"] == variants["reference"]["assembly"]
        lines.append(
            f"| {name} | {'yes' if same else 'no'} | {statistics.median(v['samples']['Find']):.2f} |"
        )
    lines += [
        "",
        "| GNATprove | Body | Flow | Proof | Open checks |",
        "|---|---|---|---|---|",
    ]
    for key, t in result["tools"].items():
        if "unsupported" in t:
            lines.append(f"| {t['unsupported']} | — | — | — | — |")
            continue
        for name in variants:
            trials = [
                r for r in result["runs"] if r["tool"] == key and r["variant"] == name
            ]
            statuses = [
                outcome(
                    [r for r in trials if r["profile"] == p], result["options"]["reps"]
                )
                for p in ("flow", "proof")
            ]
            failed = sorted({f["rule"] for r in trials for f in r.get("failures", [])})
            lines.append(
                "| "
                + " | ".join(
                    [
                        t["version"].splitlines()[0],
                        name,
                        *statuses,
                        ", ".join(failed) or "—",
                    ]
                )
                + " |"
            )
    return "\n".join(lines) + "\n"

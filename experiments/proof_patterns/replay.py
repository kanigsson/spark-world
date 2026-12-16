"""Replay each pattern and its alternative with the same proof budget."""

import argparse
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess
import sys

from alternatives import alternative

BUILD = os.environ.get("GPRBUILD", "gprbuild")
HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from research import gnat, history, timings

POST = "VC_POSTCONDITION"
PRESERVE = "VC_LOOP_INVARIANT_PRESERV"
# The only checks which may run out of steps in the alternatives.
TARGETS = {
    "Subtotals.Window": PRESERVE,
    "Subtotals.Batch": PRESERVE,
    "Sliding.Has_Pair": POST,
    "Sliding.All_Digits": POST,
    "Frames.Fill": POST,
    "Frames.Redact": PRESERVE,
    "Fields.Extract": POST,
    "Fields.Round_Down": POST,
    "Prefixes.Resume": POST,
    "Prefixes.Maximum": POST,
}
MODELS = {"Subtotals.Hits", "Subtotals.Bytes", "Prefixes.Rank", "Prefixes.Peak"}
SCANS = {"Sliding.Has_Pair.Scan", "Sliding.All_Digits.Check"}
ENTITIES = set(TARGETS) | MODELS | SCANS | {"Frames.Write"}
UNITS = {name.split(".")[0] for name in ENTITIES}


def inspect_unit(unit, data, guided):
    expected = {n for n in ENTITIES if n.startswith(unit + ".")}
    names, checks = gnat.checked_unit(data, expected | {unit})
    for name in expected:
        rules = [c["rule"] for c in checks if names[c["entity"]] == name]
        required = {"SUBPROGRAM_TERMINATION"}
        if name != "Prefixes.Peak":
            required.add(POST)
        if name in MODELS:
            required.add("VC_SUBPROGRAM_VARIANT")
        if required.difference(rules):
            raise ValueError(f"{name} missing {required.difference(rules)}")
        if unit == "Fields":
            rule, count = "VC_ASSERT", 2 if guided else 0
        elif name in SCANS:
            rule, count = PRESERVE, 1
        elif name in TARGETS and unit != "Sliding":
            rule, count = PRESERVE, 2 if guided else 1
        else:
            continue
        if rules.count(rule) != count:
            raise ValueError(f"{name} expected {count} {rule}")
    return len(checks), gnat.unproved(names, checks)


def classify(failures, guided, code):
    if code != int(bool(failures)):
        raise ValueError("exit status disagrees with report")
    if not failures:
        return "pass"
    if any(c["reason"] == "time" for c in failures):
        return "timeout"
    if guided or any(
        TARGETS.get(c["entity"]) != c["rule"] or c["reason"] != "steps"
        for c in failures
    ):
        return "unexpected"
    return "open"


def trial(folder, tool, source, steps, guided, rep):
    folder.mkdir()
    shutil.copytree(source / "src", folder / "src")
    shutil.copy(source / "patterns.gpr", folder)
    flags = [
        "-P",
        "patterns.gpr",
        "-j4",
        f"-XFIELD_STEPS={steps}",
        "--checks-as-errors=on",
        "--report=statistics",
        "--output-header",
        "--counterexamples=off",
        "--timeout=10",
    ]

    def validate(result):
        result.update(checks=0, failures=[])
        for unit in sorted(UNITS):
            report = folder / "obj/core/gnatprove" / (unit.lower() + ".spark")
            count, errors = inspect_unit(unit, json.loads(report.read_text()), guided)
            result["checks"] += count
            result["failures"].extend(errors)
        result["status"] = classify(result["failures"], guided, result["exit"])

    return history.measure(folder, tool, flags, rep, validate)


def prepare(out):
    """Freeze both inputs once and exercise them with assertions enabled."""
    guided = out / "guided"
    for path in (
        HERE / "patterns.gpr",
        HERE / "tests.gpr",
        *HERE.glob("src/*.ad?"),
        *HERE.glob("tests/*.adb"),
        ROOT / "tools/testing/testing.gpr",
        *ROOT.glob("tools/testing/src/*.ad?"),
    ):
        dest = guided / path.relative_to(ROOT)
        dest.parent.mkdir(exist_ok=True, parents=True)
        shutil.copy(path, dest)
    control = out / "alternative"
    shutil.copytree(guided, control)
    for body in (control / HERE.relative_to(ROOT) / "src").glob("*.adb"):
        body.write_text(alternative(body.stem, body.read_text()))

    inputs = {}
    for base in (guided, control):
        variant = base.name
        project = base / HERE.relative_to(ROOT)
        inputs[variant] = {
            str(p.relative_to(base)): gnat.digest(p)
            for p in base.rglob("*")
            if p.is_file()
        }
        with (base / "build.log").open("w") as log:
            subprocess.run(
                [BUILD, "-p", "-j4", "-P", "tests.gpr"],
                cwd=project,
                check=True,
                stdout=log,
                stderr=subprocess.STDOUT,
            )
        tests = subprocess.check_output(
            ["./obj/tests/check_patterns"], cwd=project, text=True
        )
        (base / "test.log").write_text(tests)
        print(variant, tests.strip(), flush=True)
    return inputs


def summary(result):
    rows = [
        "# Proof patterns",
        "",
        "Alternatives proved without the selected guidance",
        "",
        "| GNATprove | Run | Guided | Alternative | Proved directly |",
        "| --- | --- | --- | --- | --- |",
    ]
    for key, tool in result["tools"].items():
        if "unsupported" in tool:
            rows.append(f"| {tool['unsupported']} | — | — | — | — |")
            continue
        version = tool["version"].splitlines()[0]
        runs = {(r["rep"], r["variant"]): r for r in result["runs"] if r["tool"] == key}
        for rep in range(1, result["options"]["reps"] + 1):
            guided = runs[rep, "guided"]["status"]
            control = runs[rep, "alternative"]
            status = control["status"]
            solved = "—"
            if status in ("pass", "open"):
                missing = {c["entity"] for c in control["failures"]}
                solved = ", ".join(n for n in TARGETS if n not in missing) or "none"
                status = f"{len(missing)} open"
            rows.append(f"| {version} | {rep} | {guided} | {status} | {solved} |")
    return "\n".join(rows) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--workers", type=int, default=2)
    parser.add_argument("--reps", type=int, default=2)
    parser.add_argument("--field-steps", type=int, default=2500)
    parser.add_argument("provers", nargs="+")
    args = parser.parse_args()
    if min(args.workers, args.reps, args.field_steps) < 1:
        parser.error("positive workers, repetitions and field steps required")
    out = history.output("patterns-")
    print("Results in", out, flush=True)
    tools = history.tools(args.provers)
    result = dict(
        start=datetime.now(timezone.utc).isoformat(),
        revision=subprocess.check_output(
            ["git", "rev-parse", "HEAD"], cwd=ROOT, text=True
        ).strip(),
        runner={
            p.name: gnat.digest(p)
            for p in [
                *HERE.glob("*.py"),
                Path(gnat.__file__),
                Path(history.__file__),
                Path(timings.__file__),
            ]
        },
        tools=tools,
        host=platform.uname()._asdict(),
        compiler=subprocess.check_output(["gcc", "--version"], text=True),
        builder=subprocess.check_output([BUILD, "--version"], text=True),
        options=vars(args),
        cache=history.policy(),
        inputs=prepare(out),
        runs=[],
    )
    (out / "lscpu").write_bytes(subprocess.check_output(["lscpu"]))
    with ThreadPoolExecutor(args.workers) as pool:
        jobs = []
        for rep in range(1, args.reps + 1):
            order = 1 if rep % 2 else -1
            for key, tool in list(tools.items())[::order]:
                if "unsupported" in tool:
                    continue
                for variant in result["inputs"]:
                    folder = out / f"{key}-{variant}-{rep}"
                    source = out / variant / HERE.relative_to(ROOT)
                    job = pool.submit(
                        trial,
                        folder,
                        tool,
                        source,
                        args.field_steps,
                        variant == "guided",
                        rep,
                    )
                    jobs.append((key, rep, variant, job))
        for key, rep, variant, job in jobs:
            result["runs"].append(
                dict(tool=key, rep=rep, variant=variant, **job.result())
            )
    (out / "results.json").write_text(json.dumps(result, indent=2))
    table = summary(result)
    table += timings.write(out, result)
    (out / "results.md").write_text(table)
    print(table)
    if any("unsupported" in t for t in tools.values()) or any(
        run["status"] not in ("open", "pass") for run in result["runs"]
    ):
        raise SystemExit(1)


if __name__ == "__main__":
    main()

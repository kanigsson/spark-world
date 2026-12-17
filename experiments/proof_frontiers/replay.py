"""Replay a proof frontier study in a fresh directory outside the checkout."""

import argparse
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import platform
import statistics
import subprocess
import sys

from count import (
    BASE,
    OLD,
    ROOT,
    SEARCH,
    VARIANTS,
    WIDTHS,
    git,
    hashes,
    removed,
    snapshot,
    sources,
    write_inputs,
)
from proof import PROFILES, trial
from search import frontier, report

sys.path.insert(0, str(ROOT / "tools"))
from research import gnat, history, timings


def benchmark_driver(sizes):
    # Keep the original Measure subprogram, including its result check.
    driver = snapshot("bench/string_bench.adb")
    if sizes == DEFAULT_SIZES:
        return driver
    return driver.replace("[16, 256, 4096, 1_048_576]", str(sizes)).replace(
        "for Op in Operation loop", "for Op in Frequency .. Frequency loop"
    )


DEFAULT_SIZES = [16, 256, 4096, 1048576]
BOUNDARIES = [16, 127, 128, 129, 223, 224, 225, 256, 4096, 1048576]


def compile_variant(cwd, build, mode, action, measure, commands):
    widths = action == "widths"
    targets = ["tests"]
    if measure:
        targets.append("benchmark")
    for target in targets:
        command = [build, "-p", "-j4", "-P", target + ".gpr", "-XMODE=" + mode]
        if widths:
            command.extend(["-cargs:Ada", "-fopt-info-vec-optimized"])
        commands.append(command)
        with (cwd / f"{target}-{mode}.log").open("w") as log:
            subprocess.run(
                command,
                cwd=cwd,
                stdout=log,
                stderr=subprocess.STDOUT,
                check=True,
            )
            if target == "tests" and action != "build":
                subprocess.run(
                    [f"./obj/tests-{mode}/string_tests"],
                    cwd=cwd,
                    stdout=log,
                    stderr=subprocess.STDOUT,
                    check=True,
                )
    if widths or action == "search":
        assembly = subprocess.check_output(
            [
                "objdump",
                "-d",
                "--disassemble=fast_strings__count",
                f"obj/{mode}/fast_strings.o",
            ],
            cwd=cwd,
            text=True,
        )
        if "<fast_strings__count>:" not in assembly:
            raise ValueError("missing Count assembly")
        (cwd / f"count-{mode}.asm").write_text(assembly)


def native(out, action, variants):
    build = os.environ.get("GPRBUILD", "gprbuild")
    runs = {}
    testing = "tools/testing"
    inputs = {
        p: git("show", f"{BASE}:{p}")
        for p in git("ls-tree", "-r", "--name-only", BASE, testing).splitlines()
    }
    write_inputs(out, inputs)
    result = dict(
        compiler=subprocess.check_output(["gcc", "--version"], text=True),
        builder=subprocess.check_output([build, "--version"], text=True),
        testing=hashes(out, inputs),
        variants=runs,
    )
    widths = action == "widths"
    sizes = BOUNDARIES if widths or action == "search" else DEFAULT_SIZES
    modes = ["native", "scalar"] if widths else ["native"]
    binaries = []
    for name in variants:
        cwd = out / "libs" / name
        files = sources(name, isolated=False)
        for p in (
            "tests.gpr",
            "tests/string_tests.adb",
            "benchmark.gpr",
            "bench/reference.c",
        ):
            files[p] = snapshot(p)
        files["bench/string_bench.adb"] = benchmark_driver(sizes)
        write_inputs(cwd, files)
        runs[name] = dict(commands=[], samples={})
        measure = action in ("bench", "replay", "widths") and name != "omit"
        if action == "search":
            measure = not removed(name)
        for mode in modes:
            compile_variant(cwd, build, mode, action, measure, runs[name]["commands"])
            if measure:
                binaries.append((name, mode))
        runs[name]["sources"] = hashes(cwd, files)

    if action == "search":
        # Each annotation subset gets its own full build and tests. Only share
        # timings after checking that Count disassembles identically.
        def code(name):
            asm = (out / "libs" / name / "count-native.asm").read_text()
            return asm[asm.index("<fast_strings__count>:") :]

        for name, data in runs.items():
            timed = name.split("-")[0]
            if code(name) != code(timed):
                raise ValueError(f"Count code changed in {name}")
            data["timed_as"] = timed
            data["invariants"] = sources(name, True)["src/fast_strings.adb"].count(
                "Loop_Invariant"
            )
    if binaries:
        result["workload"] = (
            "FREQUENCY, every eighth byte, best of three batches, ns/call"
        )
        result["sizes"] = sizes
        for i in range(5):
            for name, mode in binaries if i % 2 == 0 else reversed(binaries):
                cwd = out / "libs" / name
                text = subprocess.check_output(
                    [f"./obj/bench-{mode}/string_bench"], cwd=cwd, text=True
                )
                (cwd / f"bench-{mode}-{i}.log").write_text(text)
                samples = runs[name].setdefault(
                    "samples" if mode == "native" else "scalar", {}
                )
                for line in text.splitlines():
                    if "FREQUENCY" in line:
                        n, _, ns, _ = line.split()
                        samples.setdefault(n, []).append(float(ns))
                if list(map(int, samples)) != sizes or any(
                    len(s) != i + 1 for s in samples.values()
                ):
                    raise ValueError("incomplete FREQUENCY output")
    return result


def proofs(out, args, result):
    tools = result["tools"] = history.tools(args.provers)
    results = result["runs"] = []
    profiles = {"flow": ["flow"], "search": ["5000", "7000"]}.get(
        args.action, list(PROFILES)
    )
    result["profiles"] = profiles
    with ThreadPoolExecutor(args.workers) as pool:
        jobs = []
        for key, tool in tools.items():
            if "unsupported" in tool:
                continue
            # The simple loop is a small end-to-end installation check.
            smoke = trial(
                out / f"smoke-{key}",
                tool,
                "simple",
                "flow" if args.action == "flow" else "7000",
                0,
            )
            tool["smoke"] = smoke
            if smoke["status"] == "error" or (
                args.action == "search" and smoke["status"] != "pass"
            ):
                continue
            for rep in range(1, args.reps + 1):
                for profile in profiles:
                    for variant in result["variants"]:
                        path = out / f"{key}-{variant}-{profile}-{rep}"
                        jobs.append(
                            (
                                key,
                                pool.submit(trial, path, tool, variant, profile, rep),
                            )
                        )
        for key, job in jobs:
            results.append(dict(tool=key, **job.result()))


def matching_trials(result, key, profile, name):
    return [
        r
        for r in result["runs"]
        if (r["tool"], r["profile"], r["variant"]) == (key, profile, name)
    ]


def frontier_table(result):
    # Group equivalent proof outcomes. A candidate must pass every repetition
    # for this particular tool and budget before it can enter the comparison.
    groups = {}
    for key, tool in result["tools"].items():
        if "version" not in tool:
            continue
        version = tool["version"].splitlines()[0]
        for profile in result["profiles"]:
            eligible = []
            for name in result["variants"]:
                rows = matching_trials(result, key, profile, name)
                if len(rows) == result["options"]["reps"] and all(
                    r["status"] == "pass" for r in rows
                ):
                    eligible.append(name)
            groups.setdefault(tuple(eligible), {}).setdefault(version, []).append(
                profile
            )
    lines = ["", "## Native frontiers by median time and number of loop invariants", ""]
    invariants = {
        n: sources(n, True)["src/fast_strings.adb"].count("Loop_Invariant")
        for n in result["variants"]
    }
    for names, settings in groups.items():
        lines += [
            "### " + (", ".join(names) if names else "No qualifying body"),
            "",
            *[
                f"- {version} ({', '.join(profiles)})"
                for version, profiles in settings.items()
            ],
            "",
            "| Bytes | Frontier |",
            "|---:|---|",
        ]
        for size in result["native"]["sizes"]:
            times = {
                n: statistics.median(
                    result["native"]["variants"][n]["samples"][str(size)]
                )
                for n in names
            }
            lines.append(
                f"| {size} | " + (", ".join(frontier(times, invariants)) or "—") + " |"
            )
        lines.append("")
    return lines


def summary(result):
    lines = ["# Count replay", ""]
    if "native" in result:
        action = result["options"]["action"]
        checked = "built" if action == "build" else "passed native tests"
        if action == "widths":
            checked = "passed native and scalar tests"
        lines += [f"All three variants {checked}.", ""]
        runs = result["native"]["variants"]
        for key, label in [("samples", "native"), ("scalar", "scalar")]:
            measured = {n: r[key] for n, r in runs.items() if r.get(key)}
            if measured:
                lines += [
                    f"Median ns/call across five {label} runs",
                    "",
                    "| Bytes | " + " | ".join(measured) + " |",
                    "|---:|" + "---:|" * len(measured),
                ]
                for size in result["native"]["sizes"]:
                    values = [
                        f"{statistics.median(s[str(size)]):.2f}"
                        for s in measured.values()
                    ]
                    lines.append(f"| {size} | " + " | ".join(values) + " |")
                lines.append("")
    if "tools" in result:
        profiles = result["profiles"]
        lines += [
            "",
            "Outcomes by repetition (number of open checks)",
            "",
            "| GNATprove | Body | " + " | ".join(profiles) + " |",
            "|---|---|" + "---|" * len(profiles),
        ]
        for key, tool in result["tools"].items():
            if "unsupported" in tool or tool["smoke"]["status"] == "error":
                lines.append(
                    "| "
                    + tool.get("unsupported", "smoke error " + key)
                    + " | unavailable |"
                    + " — |" * len(profiles)
                )
                continue
            for name in result["variants"]:
                cells = [tool["version"].splitlines()[0], name]
                for profile in profiles:
                    outcomes = []
                    for run in matching_trials(result, key, profile, name):
                        status = run["status"]
                        if run.get("failures"):
                            status += f" ({len(run['failures'])})"
                        outcomes.append(status)
                    cells.append(" / ".join(outcomes))
                lines.append("| " + " | ".join(cells) + " |")
    if result["options"]["action"] == "widths":
        lines.extend(frontier_table(result))
    return "\n".join(lines) + "\n"


def replay_count(out, args, result):
    result.update(
        variants={"widths": WIDTHS, "search": SEARCH}.get(args.action, VARIANTS),
        base=BASE,
        simple=OLD,
    )
    if args.action not in ("prove", "flow"):
        result["native"] = native(out, args.action, result["variants"])
    if args.action in ("prove", "flow", "replay", "widths", "search"):
        proofs(out, args, result)
    return any(
        "unsupported" in t
        or t["smoke"]["status"] == "error"
        or (args.action == "search" and t["smoke"]["status"] != "pass")
        for t in result.get("tools", {}).values()
    ) or any(
        r["status"] == "error"
        or (
            r["status"] != "pass"
            and (
                r["profile"] == "flow"
                or (r["profile"] == "level2" and r["variant"] != "omit")
            )
        )
        for r in result.get("runs", [])
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "action",
        choices=[
            "build",
            "test",
            "bench",
            "flow",
            "prove",
            "replay",
            "widths",
            "search",
            "cases",
            "arithmetic",
            "forms",
            "guidance",
            "scans",
            "utf8-search",
        ],
    )
    parser.add_argument("--workers", type=int, default=3)
    parser.add_argument("--reps", type=int, default=2)
    parser.add_argument("provers", nargs="*")
    args = parser.parse_intermixed_args()
    if args.reps < 1 or args.workers < 1:
        parser.error("reps and workers must be positive")
    args.provers = args.provers or ["gnatprove"]
    out = history.output(
        {
            "cases": "kernels-",
            "arithmetic": "arithmetic-",
            "forms": "forms-",
            "guidance": "guidance-",
            "scans": "scans-",
            "utf8-search": "utf8-search-",
        }.get(args.action, "count-")
    )
    print("Results in", out, flush=True)
    result = dict(
        start=datetime.now(timezone.utc).isoformat(),
        revision=git("rev-parse", "HEAD").strip(),
        runner={
            p.name: gnat.digest(p)
            for p in [
                *Path(__file__).parent.glob("*.py"),
                Path(gnat.__file__),
                Path(history.__file__),
                Path(timings.__file__),
            ]
        },
        host=platform.uname()._asdict(),
        options=vars(args),
        cache=history.policy(),
    )
    (out / "lscpu").write_bytes(subprocess.check_output(["lscpu"]))
    study = None
    if args.action in (
        "cases",
        "arithmetic",
        "forms",
        "guidance",
        "scans",
        "utf8-search",
    ):
        if args.action == "cases":
            import cases as study

            allowed = ("pass",)
        elif args.action == "arithmetic":
            import arithmetic as study

            allowed = ("pass", "open")
        elif args.action in ("guidance", "scans", "utf8-search"):
            import guidance as study

            allowed = ("pass", "unproved", "unknown", "timeout")
        else:
            import forms as study

            allowed = ("pass", "open")

        study.replay(out, args, result)
        failed = any("unsupported" in t for t in result["tools"].values()) or any(
            r["status"] not in allowed
            for r in result["runs"] + result.get("controls", [])
        )
    else:
        failed = replay_count(out, args, result)
    (out / "results.json").write_text(json.dumps(result, indent=2))
    if args.action in ("guidance", "scans", "utf8-search"):
        table = study.report(result, out)
    elif study:
        table = study.report(result)
    elif args.action == "search":
        table = report(result, out)
    else:
        table = summary(result)
    if "runs" in result:
        table += timings.write(out, result)
    (out / "results.md").write_text(table)
    print(table)
    if failed:
        raise SystemExit(1)


if __name__ == "__main__":
    main()

"""Replay the Count comparison in a fresh directory outside the checkout."""

import argparse
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import platform
import shutil
import statistics
import subprocess
import tempfile

from count import BASE, OLD, VARIANTS, git, hashes, snapshot, sources, write_inputs
from proof import PROFILES, trial


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def identify(name):
    exe = shutil.which(name)
    if not exe:
        return {"unsupported": f"{name} unavailable"}
    exe = Path(exe).resolve()
    prefix = exe.parent.parent
    spark = prefix / "libexec/spark"
    try:
        versions = subprocess.check_output([exe, "--version"], text=True)
        gcc = subprocess.check_output(
            [spark / "bin/gcc", "-dumpfullversion"], text=True
        ).strip()
        runtime = next((spark / "lib/gcc").glob(f"*/{gcc}/adainclude/system.ads"))
        binaries = [exe, runtime] + [
            spark / "bin" / n
            for n in ("gnat2why", "gnatwhy3", "alt-ergo", "cvc5", "z3")
        ]
        return dict(
            exe=str(exe),
            version=versions,
            runtime=gcc,
            sha256={p.name: digest(p) for p in binaries},
            sparklib="unused",
        )
    except (OSError, StopIteration, subprocess.CalledProcessError) as e:
        return {"unsupported": f"{exe} incomplete distribution ({e})"}


def native(out, action):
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
    for name in VARIANTS:
        cwd = out / "libs" / name
        files = sources(name, isolated=False)
        for p in (
            "tests.gpr",
            "tests/string_tests.adb",
            "benchmark.gpr",
            "bench/string_bench.adb",
            "bench/reference.c",
        ):
            files[p] = snapshot(p)
        write_inputs(cwd, files)
        runs[name] = dict(commands=[], samples={})
        targets = ["tests"]
        if action in ("bench", "replay") and name != "omit":
            targets.append("benchmark")
        for target in targets:
            command = [build, "-p", "-j4", "-P", target + ".gpr", "-XMODE=native"]
            runs[name]["commands"].append(command)
            with (cwd / (target + ".log")).open("w") as log:
                subprocess.run(
                    command, cwd=cwd, stdout=log, stderr=subprocess.STDOUT, check=True
                )
                if target == "tests" and action != "build":
                    subprocess.run(
                        ["./obj/tests-native/string_tests"],
                        cwd=cwd,
                        stdout=log,
                        stderr=subprocess.STDOUT,
                        check=True,
                    )
        runs[name]["sources"] = hashes(cwd, files)

    if action in ("bench", "replay"):
        result["workload"] = (
            "FREQUENCY, every eighth byte, best of three batches, ns/call"
        )
        for i in range(5):
            for name in ("simple", "block") if i % 2 == 0 else ("block", "simple"):
                cwd = out / "libs" / name
                text = subprocess.check_output(
                    ["./obj/bench-native/string_bench"], cwd=cwd, text=True
                )
                (cwd / f"bench-{i}.log").write_text(text)
                samples = runs[name]["samples"]
                for line in text.splitlines():
                    if "FREQUENCY" in line:
                        n, _, ns, _ = line.split()
                        samples.setdefault(n, []).append(float(ns))
                if list(map(int, samples)) != [16, 256, 4096, 1048576] or any(
                    len(s) != i + 1 for s in samples.values()
                ):
                    raise ValueError("incomplete FREQUENCY output")
    return result


def proofs(out, args, result):
    tools = result["tools"] = {
        str(i): identify(tool) for i, tool in enumerate(args.provers, 1)
    }
    results = result["runs"] = []
    profiles = ["flow"] if args.action == "flow" else list(PROFILES)
    result["profiles"] = profiles
    with ThreadPoolExecutor(args.workers) as pool:
        jobs = []
        for key, tool in tools.items():
            if "unsupported" in tool:
                continue
            # The simple loop is a small end-to-end installation check.
            smoke = trial(
                out / f"smoke-{key}",
                tool["exe"],
                "simple",
                "flow" if args.action == "flow" else "7000",
                0,
            )
            tool["smoke"] = smoke
            if smoke["status"] == "error":
                continue
            for rep in range(1, args.reps + 1):
                for profile in profiles:
                    for variant in VARIANTS:
                        path = out / f"{key}-{variant}-{profile}-{rep}"
                        jobs.append(
                            (
                                key,
                                pool.submit(
                                    trial, path, tool["exe"], variant, profile, rep
                                ),
                            )
                        )
        for key, job in jobs:
            results.append(dict(tool=key, **job.result()))


def summary(result):
    lines = ["# Count replay", ""]
    if "native" in result:
        action = result["options"]["action"]
        checked = "built" if action == "build" else "passed native tests"
        lines += [f"All three variants {checked}.", ""]
        runs = result["native"]["variants"]
        if runs["simple"]["samples"]:
            lines += [
                "Median ns/call across five runs",
                "",
                "| Bytes | Simple | Block |",
                "|---:|---:|---:|",
            ]
            for n, values in runs["simple"]["samples"].items():
                block = runs["block"]["samples"][n]
                lines.append(
                    f"| {n} | {statistics.median(values):.2f} | {statistics.median(block):.2f} |"
                )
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
            for name in VARIANTS:
                cells = [tool["version"].splitlines()[0], name]
                for profile in profiles:
                    outcomes = []
                    for run in result["runs"]:
                        if (run["tool"], run["variant"], run["profile"]) == (
                            key,
                            name,
                            profile,
                        ):
                            status = run["status"]
                            if run.get("failures"):
                                status += f" ({len(run['failures'])})"
                            outcomes.append(status)
                    cells.append(" / ".join(outcomes))
                lines.append("| " + " | ".join(cells) + " |")
    return "\n".join(lines) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "action", choices=["build", "test", "bench", "flow", "prove", "replay"]
    )
    parser.add_argument("--workers", type=int, default=3)
    parser.add_argument("--reps", type=int, default=2)
    parser.add_argument("provers", nargs="*")
    args = parser.parse_intermixed_args()
    if args.reps < 1 or args.workers < 1:
        parser.error("reps and workers must be positive")
    args.provers = args.provers or ["gnatprove"]
    out = Path(tempfile.mkdtemp(prefix="count-"))
    print("Results in", out, flush=True)
    result = dict(
        start=datetime.now(timezone.utc).isoformat(),
        revision=git("rev-parse", "HEAD").strip(),
        runner={p.name: digest(p) for p in Path(__file__).parent.glob("*.py")},
        base=BASE,
        simple=OLD,
        host=platform.uname()._asdict(),
        options=vars(args),
        cache="fresh directories, GNATPROVE_CACHE unset",
    )
    (out / "lscpu").write_bytes(subprocess.check_output(["lscpu"]))
    if args.action not in ("prove", "flow"):
        result["native"] = native(out, args.action)
    if args.action in ("prove", "flow", "replay"):
        proofs(out, args, result)
    (out / "results.json").write_text(json.dumps(result, indent=2))
    table = summary(result)
    (out / "results.md").write_text(table)
    print(table)
    if any(
        "unsupported" in t or t["smoke"]["status"] == "error"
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
    ):
        raise SystemExit(1)


if __name__ == "__main__":
    main()

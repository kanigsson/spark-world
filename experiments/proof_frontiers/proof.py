"""Run a cold Count proof and validate the scope of the GNATprove report."""

import json
import os
from pathlib import Path
import subprocess
import time

from count import hashes, sources, write_inputs

PROFILES = {
    "level2": ["--level=2"],
    **{
        str(n): [
            "--prover=altergo",
            f"--steps={n}",
            "--timeout=5",
            "--counterexamples=off",
        ]
        for n in (3000, 5000, 7000, 10000)
    },
}


def inspect_report(data, variant, flow=False):
    names = {int(key): ent["name"] for key, ent in data["entities"].items()}
    required = {"Fast_Strings.Count", "Fast_Strings.Prefix_Count"}
    if variant != "simple":
        required.add("Fast_Strings.Count.Tally")
    analyzed = {names[int(k)] for k, v in data["spark"].items() if v == "all"}
    if analyzed != required | {"Fast_Strings"}:
        raise ValueError(f"unexpected analysis scope: {analyzed}")
    if (
        data.get("pragma_assume")
        or data["skip_proof"]
        or data["skip_flow_proof"]
        or data["stop_reason"]
        != ("STOP_REASON_FLOW_MODE" if flow else "STOP_REASON_NONE")
        or data["progress"] != ("PROGRESS_FLOW" if flow else "PROGRESS_PROOF")
    ):
        raise ValueError("assumed, skipped or incomplete analysis")

    checks = data["flow"] + data.get("proof", [])
    if any(c.get("suppressed") or "justification" in c for c in checks):
        raise ValueError("justified check")
    if not flow:
        # Tally has one preservation check per invariant. Removing the bound
        # must leave the equality, even when Count alone proves successfully.
        if variant != "simple":
            tally = [
                c
                for c in checks
                if names[c["entity"]] == "Fast_Strings.Count.Tally"
                and c["rule"] == "VC_LOOP_INVARIANT_PRESERV"
            ]
            if len(tally) != (1 if variant == "omit" else 2):
                raise ValueError("missing Tally preservation checks")
        for name in required:
            rules = {c["rule"] for c in checks if names[c["entity"]] == name}
            expected = {
                "VC_POSTCONDITION",
                "SUBPROGRAM_TERMINATION",
                "VC_OVERFLOW_CHECK",
            }
            if name.endswith("Prefix_Count"):
                expected.add("VC_SUBPROGRAM_VARIANT")
            else:
                expected.add("VC_LOOP_INVARIANT_PRESERV")
            if expected - rules:
                raise ValueError(f"{name} missing {expected - rules}")
    failures = []
    for c in checks:
        if c["severity"] != "info":
            why = c["unproved_status"]
            reason = next(
                (k for k in ("time", "steps", "memory") if why.get(k)), "unknown"
            )
            failures.append(
                dict(
                    entity=names[c["entity"]],
                    rule=c["rule"],
                    line=c["line"],
                    reason=reason,
                )
            )
    return failures


def trial(directory, tool, variant, profile, rep):
    directory.mkdir()
    files = sources(variant, isolated=True)
    write_inputs(directory, files)
    exe = Path(tool)
    prefix = exe.parent.parent
    env = os.environ.copy()
    env.pop("GNATPROVE_CACHE", None)
    env["GPR_PROJECT_PATH"] = str(prefix / "lib/gnat")
    env["PATH"] = os.pathsep.join(
        [str(exe.parent), str(prefix / "libexec/spark/bin"), env["PATH"]]
    )
    flow = profile == "flow"
    flags = ["--mode=flow"] if flow else PROFILES[profile]
    command = [
        tool,
        "-P",
        "fast_strings.gpr",
        "-j2",
        "--checks-as-errors=on",
        "--report=statistics",
        "--output-header",
        *flags,
    ]
    start = time.monotonic()
    with (directory / "log").open("w") as log:
        with subprocess.Popen(
            command, env=env, cwd=directory, stdout=log, stderr=subprocess.STDOUT
        ) as proc:
            # Collect this process and its children separately from parallel trials.
            _, status, usage = os.wait4(proc.pid, 0)
            proc.returncode = os.waitstatus_to_exitcode(status)
    result = dict(
        variant=variant,
        profile=profile,
        rep=rep,
        wall=round(time.monotonic() - start, 3),
        cpu=round(usage.ru_utime + usage.ru_stime, 3),
        peak_kib=usage.ru_maxrss,
        command=command,
        exit=proc.returncode,
        folder=directory.name,
    )
    try:
        result["sources"] = hashes(directory, files)
        report = directory / "obj/normal/gnatprove/fast_strings.spark"
        data = json.loads(report.read_text())
        failures = inspect_report(data, variant, flow)
        if proc.returncode != int(bool(failures)):
            raise ValueError("exit status disagrees with report")
        result.update(
            checks=len(data["flow"]) + len(data.get("proof", [])), failures=failures
        )
        result["status"] = (
            "pass"
            if not failures
            else (
                "timeout"
                if any(f["reason"] == "time" for f in failures)
                else "unproved"
            )
        )
    except (OSError, ValueError, KeyError, TypeError) as exc:
        result.update(status="error", detail=str(exc))
    (directory / "result.json").write_text(json.dumps(result, indent=2))
    print(directory.name, result["status"], result.get("detail", ""), flush=True)
    return result

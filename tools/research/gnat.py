"""Shared installation identity, cold execution and GNATprove report checks."""

import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import time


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


def run_proof(directory, command):
    tool = command[0]
    exe = Path(tool)
    prefix = exe.parent.parent
    env = os.environ.copy()
    env.pop("GNATPROVE_CACHE", None)
    env["GPR_PROJECT_PATH"] = str(prefix / "lib/gnat")
    env["PATH"] = os.pathsep.join(
        [str(exe.parent), str(prefix / "libexec/spark/bin"), env["PATH"]]
    )
    start = time.monotonic()
    with (directory / "log").open("w") as log:
        with subprocess.Popen(
            command, env=env, cwd=directory, stdout=log, stderr=subprocess.STDOUT
        ) as proc:
            # Collect this process and its children separately from parallel trials.
            _, status, usage = os.wait4(proc.pid, 0)
            proc.returncode = os.waitstatus_to_exitcode(status)
    return dict(
        wall=round(time.monotonic() - start, 3),
        cpu=round(usage.ru_utime + usage.ru_stime, 3),
        peak_kib=usage.ru_maxrss,
        command=command,
        exit=proc.returncode,
        folder=directory.name,
    )


def checked_unit(data, expected, flow=False):
    names = {int(key): ent["name"] for key, ent in data["entities"].items()}
    analyzed = {names[int(k)] for k, v in data["spark"].items() if v == "all"}
    if analyzed != expected:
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
    return names, checks


def failure_reason(check):
    if "unproved_status" in check:
        why = check["unproved_status"]
        return next((k for k in ("time", "steps", "memory") if why.get(k)), "unknown")

    # FSF 15 reports individual Why3 attempts instead of an aggregate.
    # An unrecognized answer is not evidence that a step limit was hit.
    def attempts(goals):
        for goal in goals:
            for attempt in goal["proof_attempts"].values():
                yield " ".join(attempt["result"].split())
            for children in goal["transformations"].values():
                yield from attempts(children)

    results = set(attempts(check["check_tree"]))
    results.discard("Valid")
    if "Timeout" in results:
        return "time"
    if results == {"Step limit exceeded"}:
        return "steps"
    return "unknown"


def proof_status(failures):
    """Only explicit resource limits support a comparison at a fixed budget."""
    reasons = {f["reason"] for f in failures}
    if not reasons:
        return "pass"
    if "time" in reasons:
        return "timeout"
    return "unproved" if reasons == {"steps"} else "unknown"


def unproved(names, checks):
    failures = []
    for c in checks:
        if c["severity"] != "info":
            failures.append(
                dict(
                    entity=names[c["entity"]],
                    rule=c["rule"],
                    line=c["line"],
                    reason=failure_reason(c),
                )
            )
    return failures

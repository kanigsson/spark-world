"""Run a cold Count proof and validate the scope of the GNATprove report."""

import json
import sys

from count import ROOT, hashes, removed, sources, write_inputs

sys.path.insert(0, str(ROOT / "tools"))
from research.gnat import checked_unit, run_proof, unproved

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
    required = {"Fast_Strings.Count", "Fast_Strings.Prefix_Count"}
    if variant != "simple":
        required.add("Fast_Strings.Count.Tally")
    names, checks = checked_unit(data, required | {"Fast_Strings"}, flow)
    if not flow:
        # Removing a bound must leave the prefix equalities in the report.
        counts = {"Fast_Strings.Count": 1}
        if variant != "simple":
            drop = removed(variant)
            counts = {
                "Fast_Strings.Count.Tally": 2 - ("part" in drop),
                "Fast_Strings.Count": 3 - ("done" in drop),
            }
        for name, count in counts.items():
            for rule in ("VC_LOOP_INVARIANT_PRESERV", "VC_LOOP_INVARIANT_INIT"):
                found = sum(
                    names[c["entity"]] == name and c["rule"] == rule for c in checks
                )
                if found != count:
                    raise ValueError(
                        f"missing preservation or initialization checks for {name}: expected {count} {rule}"
                    )
        for name in required:
            rules = {c["rule"] for c in checks if names[c["entity"]] == name}
            expected = {
                "VC_POSTCONDITION",
                "SUBPROGRAM_TERMINATION",
                "VC_OVERFLOW_CHECK",
            }
            if name.endswith("Prefix_Count"):
                expected.add("VC_SUBPROGRAM_VARIANT")
            elif name == "Fast_Strings.Count" and variant != "simple":
                expected.add("VC_LOOP_VARIANT")
            if expected - rules:
                raise ValueError(f"{name} missing {expected - rules}")
    return unproved(names, checks)


def trial(directory, tool, variant, profile, rep):
    directory.mkdir()
    files = sources(variant, isolated=True)
    write_inputs(directory, files)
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
    result = run_proof(directory, command)
    result.update(variant=variant, profile=profile, rep=rep)
    try:
        result["sources"] = hashes(directory, files)
        report = directory / "obj/normal/gnatprove/fast_strings.spark"
        data = json.loads(report.read_text())
        failures = inspect_report(data, variant, flow)
        if result["exit"] != int(bool(failures)):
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

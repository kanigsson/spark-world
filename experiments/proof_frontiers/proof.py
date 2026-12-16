"""Run a cold Count proof and validate the scope of the GNATprove report."""

import json
import sys

from count import ROOT, hashes, sources, write_inputs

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

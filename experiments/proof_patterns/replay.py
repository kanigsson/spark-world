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

from alternatives import (
    ATTEMPTS,
    CONTRACTS,
    REVERSE_GOALS,
    UPDATES,
    alternative,
    attempt_contract,
    copy_element,
    copy_whole,
    model_invariant,
    omit_order,
    prefix_steps,
    push_contract,
    replace_contract,
    reverse_goal,
    sorted_contract,
)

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
    "Witnesses.Maximum": POST,
    "Witnesses.Has_Drop": POST,
    "Accounting.Reserve": POST,
    "Accounting.Move": POST,
    "Permutations.Agree": POST,
    "Permutations.Idempotent": POST,
    "Suffixes.Count": PRESERVE,
    "Suffixes.Find": PRESERVE,
    "Overlaps.Paint": POST,
    "Overlaps.Shift_Twice": POST,
    "Searches.First": POST,
    "Searches.Last": POST,
}
MODELS = {
    "Subtotals.Hits",
    "Subtotals.Bytes",
    "Prefixes.Rank",
    "Prefixes.Peak",
    "Accounting.Used",
    "Permutations.Count",
    "Suffixes.Hits",
}
SCANS = {"Sliding.Has_Pair.Scan", "Sliding.All_Digits.Check"}
ENTITIES = (
    set(TARGETS)
    | MODELS
    | SCANS
    | {
        "Frames.Write",
        "Accounting.Marked",
        "Permutations.Ordered",
        "Permutations.Same_Values",
        "Permutations.Unique",
        "Permutations.Absent",
        "Permutations.Maximum",
        "Permutations.Swap",
        "Permutations.Selection",
        "Permutations.Bubble",
        "Suffixes.Is_First",
        "Overlaps.Shift",
    }
)
UNITS = {name.split(".")[0] for name in ENTITIES}


API = {
    "Vectors": {
        "Vector",
        "Model",
        "Append",
        "Is_Append",
        "Empty",
        "Length",
        "Element",
        "Push",
        "Pop",
    },
    "Clients": {
        "Equivalent",
        "Push_Two",
        "Read_Last",
        "Preserve",
        "Extend",
        "Cancel",
        "Build_Both",
        "Without",
        "Filter",
    },
    "Attempts": {"Try_Push"},
    "Capacity_Clients": {"Filled", "Equivalent", "Compare", "Guarded", "Reported"},
    "Copies": {"Buffer", "Length", "Element", "Create", "Copy"},
    "Copy_Models": {"Updated", "Equivalent"},
    "Copy_Clients": {"Read_Back", "Preserve"},
    "Reversals": {"In_Place", "Rebuilt"},
    "Reverse_Clients": {"Equivalent", "Compare"},
    "Sorted_Vectors": {
        "Vector",
        "Contents",
        "Sorted",
        "Fits",
        "Inserted",
        "Deleted",
        "Insert",
        "Delete",
    },
    "Sorted_Clients": {"After_Insert", "After_Delete", "Insert_Order", "Delete_Order"},
    "Vectors.Updates": {"Replace"},
    "Update_Clients": {
        "Equivalent",
        "Read_Back",
        "Preserve",
        "Overwrite",
        "Swap",
        "Fill",
    },
}
# Include just the selected study's clients, implementation and dependencies.
API_UNITS = {
    "api": ("Vectors", "Clients"),
    "capacity": ("Vectors", "Attempts", "Capacity_Clients"),
    "sorted": ("Sorted_Vectors", "Sorted_Clients"),
    "copy": ("Vectors", "Vectors.Updates", "Copy_Models", "Copies", "Copy_Clients"),
    "replace": ("Vectors", "Vectors.Updates", "Update_Clients"),
    "reverse": (
        "Vectors",
        "Vectors.Updates",
        "Update_Clients",
        "Reversals",
        "Reverse_Clients",
    ),
}
PROFILES = {
    "guidance": ["guided", "alternative"],
    "prefix": ["prefix-direct", "prefix-step", "prefix-hidden"],
    "api": list(CONTRACTS),
    "replace": list(UPDATES),
    "copy": ["copy-element", "copy-model", "copy-whole"],
    "reverse": list(REVERSE_GOALS),
    "sorted": ["sorted-invariant", "sorted-operations"],
    "capacity": list(ATTEMPTS),
}
MAINS = {
    "guidance": "check_patterns",
    "prefix": "check_patterns",
    "api": "check_vectors",
    "replace": "check_updates",
    "copy": "check_copies",
    "reverse": "check_reversals",
    "sorted": "check_sorted",
    "capacity": "check_capacity",
}


def stem(unit):
    return unit.lower().replace(".", "-")


def inspect_unit(unit, data, guided, variant=None):
    whole = variant == "copy-whole"
    expected = {n for n in ENTITIES if n.startswith(unit + ".")}
    if unit in API:
        expected = {f"{unit}.{n}" for n in API[unit]}
    if unit == "Prefixes" and variant in ("prefix-step", "prefix-hidden"):
        expected.update(("Prefixes.Rank_Step", "Prefixes.Peak_Step"))
    if whole and unit == "Copies":
        expected.add("Copies.Model")
    names, checks = gnat.checked_unit(data, expected | {unit})
    if unit == "Sorted_Vectors":
        invariant = variant == "sorted-invariant"
        default = "VC_INVARIANT_CHECK_ON_DEFAULT_VALUE"
        if sum(c["rule"] == default for c in checks) != int(invariant):
            raise ValueError("unexpected default invariant checks")
        for operation in ("Vector", "Insert", "Delete"):
            entity = f"{unit}.{operation}"
            rules = [c["rule"] for c in checks if names[c["entity"]] == entity]
            if ("VC_INVARIANT_CHECK" in rules) != invariant:
                raise ValueError(f"unexpected invariant checks on {entity}")
            if operation == "Vector" and "VC_DEFAULT_INITIAL_CONDITION" not in rules:
                raise ValueError("missing default initial condition")
    for name in expected - {"Vectors.Vector", "Copies.Buffer", "Sorted_Vectors.Vector"}:
        rules = [c["rule"] for c in checks if names[c["entity"]] == name]
        required = {"SUBPROGRAM_TERMINATION"}
        observer = name in ("Copies.Length", "Copies.Element")
        if name == "Attempts.Try_Push" and variant == "capacity-cases":
            required.update(("VC_DISJOINT_CASES", "VC_COMPLETE_CASES"))
            if rules.count("VC_CONTRACT_CASE") != 2:
                raise ValueError("expected both Try_Push cases")
        elif name not in (
            "Capacity_Clients.Filled",
            "Prefixes.Peak",
            "Permutations.Ordered",
            "Permutations.Same_Values",
            "Suffixes.Is_First",
            "Vectors.Append",
            "Vectors.Is_Append",
            "Sorted_Vectors.Sorted",
            "Sorted_Vectors.Fits",
            "Sorted_Vectors.Inserted",
            "Sorted_Vectors.Deleted",
        ) and (whole or not observer):
            required.add(POST)
        if observer and not whole and POST in rules:
            raise ValueError(f"unexpected observer postcondition on {name}")
        if name in MODELS or name == "Clients.Without":
            required.add("VC_SUBPROGRAM_VARIANT")
        if required.difference(rules):
            raise ValueError(f"{name} missing {required.difference(rules)}")
        if name == "Copy_Models.Equivalent":
            rule, count = "VC_ASSERT", 1
        elif unit == "Overlaps" and name in TARGETS:
            rule, count = "VC_ASSERT", int(guided)
        elif name in ("Permutations.Agree", "Permutations.Idempotent"):
            rule = "VC_PRECONDITION"
            count = 1 + int(name == "Permutations.Agree") + int(guided)
        elif name == "Permutations.Bubble":
            rule, count = PRESERVE, 5
        elif unit == "Fields":
            rule, count = "VC_ASSERT", 2 if guided else 0
        elif name in (
            "Permutations.Maximum",
            "Permutations.Unique",
            "Permutations.Selection",
            "Suffixes.Count",
            "Update_Clients.Fill",
            "Copies.Copy",
            "Reversals.In_Place",
            "Reversals.Rebuilt",
        ):
            rule, count = PRESERVE, 2
        elif name in ("Capacity_Clients.Guarded", "Capacity_Clients.Reported"):
            rule, count = PRESERVE, 3
        elif unit == "Witnesses":
            rule, count = PRESERVE, 3 if guided else 2
        elif name in ("Accounting.Reserve", "Accounting.Move"):
            # The two Used calls and, for Move, the Reserve call remain.
            rule = "VC_PRECONDITION"
            count = 2 + int(name == "Accounting.Move") + int(guided)
        elif name in SCANS | {
            "Copies.Create",
            "Accounting.Marked",
            "Permutations.Absent",
            "Permutations.Swap",
            "Suffixes.Find",
            "Searches.First",
            "Searches.Last",
            "Clients.Extend",
            "Clients.Filter",
        }:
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
    if (
        guided
        or len({c["entity"] for c in failures}) != len(failures)
        or any(
            TARGETS.get(c["entity"]) != c["rule"] or c["reason"] != "steps"
            for c in failures
        )
    ):
        return "unexpected"
    return "open"


def trial(folder, tool, source, steps, profile, variant, rep, api_z3):
    api = profile in API_UNITS
    project = "api.gpr" if api else "patterns.gpr"
    src = "api" if api else "src"
    reports = folder / "obj" / ("api" if api else "core") / "gnatprove"
    folder.mkdir()
    if api:
        (folder / src).mkdir()
        for unit in API_UNITS[profile]:
            for suffix in (".ads", ".adb"):
                shutil.copy(source / src / (stem(unit) + suffix), folder / src)
    else:
        shutil.copytree(source / src, folder / src)
    shutil.copy(source / project, folder)
    sources = history.inputs(folder)
    flags = [
        "-P",
        project,
        "-j4",
        "--checks-as-errors=on",
        "--report=statistics",
        "--output-header",
        "--counterexamples=off",
        "--timeout=10",
    ]

    units = API_UNITS.get(profile, UNITS)
    if profile == "prefix":
        units = {"Prefixes"}
        flags.extend(("-u", "prefixes.adb"))
    elif not api:
        flags.append(f"-XFIELD_STEPS={steps}")
    elif api_z3:
        flags.append("--prover=z3")

    def validate(result):
        result.update(checks=0, failures=[])
        result["unit_checks"] = {}
        for unit in sorted(units):
            report = reports / (stem(unit) + ".spark")
            count, errors = inspect_unit(
                unit,
                json.loads(report.read_text()),
                variant != "alternative",
                variant,
            )
            result["unit_checks"][unit] = count
            result["checks"] += count
            result["failures"].extend(errors)
        result["status"] = classify(
            result["failures"], variant != "alternative", result["exit"]
        )

    run = history.measure(folder, tool, flags, rep, validate)
    return dict(run, sources=sources, profile=profile)


def variants(profiles):
    return [(v, profile) for profile, names in profiles.items() for v in names]


def prepare(out, profiles, use_model, omit_client_order):
    """Freeze the inputs once and exercise them with assertions enabled."""
    guided = out / "guided"
    for path in (
        HERE / "patterns.gpr",
        HERE / "tests.gpr",
        HERE / "api.gpr",
        *HERE.glob("api/*.ad?"),
        *HERE.glob("src/*.ad?"),
        *HERE.glob("tests/*.adb"),
        ROOT / "tools/testing/testing.gpr",
        *ROOT.glob("tools/testing/src/*.ad?"),
    ):
        dest = guided / path.relative_to(ROOT)
        dest.parent.mkdir(exist_ok=True, parents=True)
        shutil.copy(path, dest)
    if "guidance" in profiles:
        control = out / "alternative"
        shutil.copytree(guided, control)
        for body in (control / HERE.relative_to(ROOT) / "src").glob("*.adb"):
            body.write_text(alternative(body.stem, body.read_text()))

    for variant in profiles.get("prefix", []):
        base = out / variant
        shutil.copytree(guided, base)
        body = base / HERE.relative_to(ROOT) / "src/prefixes.adb"
        body.write_text(
            prefix_steps(
                body.read_text(),
                lemmas=variant != "prefix-direct",
                hidden=variant == "prefix-hidden",
            )
        )

    for profile, filename, edit in [
        ("api", "vectors.ads", push_contract),
        ("replace", "vectors-updates.ads", replace_contract),
        ("reverse", "reverse_clients.ads", reverse_goal),
        ("sorted", "sorted_vectors.ads", sorted_contract),
        ("capacity", "attempts.ads", attempt_contract),
    ]:
        for variant in profiles.get(profile, []):
            base = out / variant
            shutil.copytree(guided, base)
            spec = base / HERE.relative_to(ROOT) / "api" / filename
            spec.write_text(edit(spec.read_text(), variant))
            if profile == "sorted" and omit_client_order:
                client = spec.with_name("sorted_clients.ads")
                client.write_text(omit_order(client.read_text()))
            if profile == "replace" and use_model:
                body = spec.with_name("update_clients.adb")
                body.write_text(model_invariant(body.read_text()))

    for variant in profiles.get("copy", []):
        base = out / variant
        shutil.copytree(guided, base)
        api = base / HERE.relative_to(ROOT) / "api"
        if variant == "copy-element":
            body = api / "copies.adb"
            body.write_text(copy_element(body.read_text()))
        elif variant == "copy-whole":
            spec = api / "copies.ads"
            spec.write_text(copy_whole(spec.read_text()))

    inputs = {}
    for variant, profile in variants(profiles):
        base = out / variant
        main = MAINS[profile]
        project = base / HERE.relative_to(ROOT)
        inputs[variant] = {
            str(p.relative_to(base)): gnat.digest(p)
            for p in base.rglob("*")
            if p.is_file()
        }
        with (base / "build.log").open("w") as log:
            subprocess.run(
                [BUILD, "-p", "-j4", "-P", "tests.gpr", main + ".adb"],
                cwd=project,
                check=True,
                stdout=log,
                stderr=subprocess.STDOUT,
            )
        tests = subprocess.check_output([f"./obj/tests/{main}"], cwd=project, text=True)
        (base / "test.log").write_text(tests)
        print(variant, tests.strip(), flush=True)
    return inputs


def guidance_rows(result):
    rows = [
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
    return rows


def summary(result):
    rows = ["# Proof patterns"]
    if "guidance" in result["profile_variants"]:
        rows += guidance_rows(result)
    for profile, operation in [
        ("api", "Push"),
        ("replace", "Replace"),
        ("copy", "Copy"),
        ("reverse", "Reverse"),
        ("sorted", "Sorted vector"),
        ("capacity", "Bounded append"),
        ("prefix", "Prefix"),
    ]:
        if profile in result["profile_variants"]:
            rows += comparison_rows(result, profile, operation)
    return "\n".join(rows) + "\n"


def comparison_rows(result, profile, operation):
    z3_only = profile == "prefix" or result["options"]["api_z3"]
    solvers = "Z3 only" if z3_only else "Z3 and cvc5"
    subject = "guidance" if profile == "prefix" else "contracts"
    if profile == "sorted" and result["options"]["omit_order"]:
        solvers += ", client input order omitted"
    if profile == "replace":
        accessor = "Model" if result["options"]["model_invariant"] else "Element"
        solvers += f", {accessor} in Fill"
    rows = [
        "",
        f"## {operation} {subject} ({solvers})",
        "",
        "| GNATprove | Run | Variant | Status | Checks | Open obligations |",
        "| --- | --- | --- | --- | ---: | --- |",
    ]
    for run in result["runs"]:
        if run["profile"] != profile:
            continue
        version = result["tools"][run["tool"]]["version"].splitlines()[0]
        issues = ", ".join(
            f"{c['entity']} {c['rule']} ({c['reason']})"
            for c in run.get("failures", [])
        )
        rows.append(
            f"| {version} | {run['rep']} | {run['variant']} | {run['status']} "
            f"| {run.get('checks', '—')} | {issues or run.get('detail', '—')} |"
        )
    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--workers", type=int, default=2)
    parser.add_argument("--reps", type=int, default=2)
    parser.add_argument("--field-steps", type=int, default=2500)
    selection = parser.add_mutually_exclusive_group()
    for profile, subject in [
        ("api", "Push contracts"),
        ("replace", "Replace contracts"),
        ("copy", "range copy invariants and APIs"),
        ("reverse", "equality goals for the two reversals"),
        ("sorted", "sortedness on the type and on update operations"),
        ("capacity", "bounded append and retry contracts"),
        ("prefix", "recursive expressions and step lemmas"),
        ("guidance", "the small examples with and without the selected guidance"),
    ]:
        selection.add_argument(
            f"--{profile}-only",
            dest="only",
            action="store_const",
            const=profile,
            help=f"only compare {subject}",
        )
    parser.add_argument(
        "--omit-order",
        action="store_true",
        help="omit sortedness from both client preconditions in the sorted study",
    )
    parser.add_argument(
        "--api-z3", action="store_true", help="require Z3 alone for the API studies"
    )
    parser.add_argument(
        "--model-invariant",
        action="store_true",
        help="use model indexing in Fill for both Replace contracts",
    )
    parser.add_argument("provers", nargs="+")
    args = parser.parse_args()
    if args.omit_order and args.only != "sorted":
        parser.error("--omit-order requires --sorted-only")
    if args.model_invariant and args.only != "replace":
        parser.error("--model-invariant requires --replace-only")
    if min(args.workers, args.reps, args.field_steps) < 1:
        parser.error("positive workers, repetitions and field steps required")
    out = history.output("patterns-")
    print("Results in", out, flush=True)
    tools = history.tools(args.provers)
    profiles = {args.only: PROFILES[args.only]} if args.only else PROFILES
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
        inputs=prepare(out, profiles, args.model_invariant, args.omit_order),
        profile_variants=profiles,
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
                for variant, profile in variants(profiles)[::order]:
                    folder = out / f"{key}-{variant}-{rep}"
                    source = out / variant / HERE.relative_to(ROOT)
                    job = pool.submit(
                        trial,
                        folder,
                        tool,
                        source,
                        args.field_steps,
                        profile,
                        variant,
                        rep,
                        args.api_z3,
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

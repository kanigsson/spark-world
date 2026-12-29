"""Rebuild and audit both matching proofs with the Lean distribution."""

import argparse
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

from export import generate


HERE = Path(__file__).resolve().parent
SRC = HERE.parent / "src"


def regexp_model(src=SRC):
    return generate(
        [f"{src}/regexp_positions.ads:Language", f"{src}/regexp_positions.adb:Lemma_Step"]
    )


def effects_model(project=HERE.parent):
    translator = HERE.parent / "../../experiments/spark_to_lean/translate.py"
    operations = (
        "None",
        "Epsilon",
        "Leaf",
        "Choose",
        "Join",
        "Multiply",
        "Eligible",
        "Intersect",
        "Final",
    )
    sequences = ("Start", "Next_At", "Accepting")
    return subprocess.check_output(
        [
            sys.executable,
            "-B",
            translator,
            "-P",
            project / "spark_patterns.gpr",
            *(f"{project}/src/regexp_effects.ads:{op}" for op in operations),
            *(f"{project}/src/regexp_sequences.ads:{op}" for op in sequences),
        ],
        text=True,
    )


GENERATED = {"Generated", "Effects"}


ORDERED = (
    "Search",
    "Priorities",
    "Repetition",
    "Groups",
    "Stride",
    "Atoms",
    "Scan",
    "Grammar",
    "Segments",
    "Offsets",
    "Storage",
    "Language",
    "Machine",
    "Refine",
    "Correct",
    "Frames",
    "Transfer",
)
POSITIONS = (
    "Position",
    "Projection",
    "PathAlgebra",
    "Frontier",
    "Tokens",
    "Packed",
    "Effects",
    "EffectsProof",
    "Ada",
    "SequencesProof",
    "Generated",
    "Correspondence",
)
REQUIRED = {
    "Regpat.answer_first",
    "Regpat.atomic_first",
    "Regpat.choices_first",
    "Regpat.try_from_first",
    "Regpat.group_budget",
    "Regpat.try_endpoints_eq",
    "Regpat.Segments.scan_grammar",
    "Regpat.Segments.alternative_cut",
    "Regpat.Segments.group_cut",
    "Regpat.Segments.peak_suffices",
    "Regpat.Segments.can_enter",
    "Regpat.capped_eq",
    "Regpat.Machine.compiled_search",
    "Regpat.Machine.verified_search",
}
STANDARD = {"propext", "Classical.choice", "Quot.sound"}


def audit(directory, required, output):
    source = (directory / "Audit.lean").read_text()
    names = re.findall(r"^#print axioms (\S+)$", source, re.M)
    if missing := required - set(names):
        raise SystemExit(f"Missing main correctness theorems: {sorted(missing)}")
    for name in names:
        report = re.search(
            rf"^'{re.escape(name)}' (?:depends on axioms: \[([^\]]*)\]|does not depend on any axioms)$",
            output,
            re.M,
        )
        if not report:
            raise SystemExit(f"Missing axiom report for {name}")
        dependencies = set(report[1].split(", ")) if report[1] else set()
        if dependencies - STANDARD:
            raise SystemExit(f"Unexpected dependencies of {name}: {dependencies - STANDARD}")
    print(f"Checked {len(names)} results with only standard Lean axioms")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--replay", type=Path, help="compiled Ada trace driver")
    args = parser.parse_args()
    lean = shutil.which(os.environ.get("LEAN", "lean"))
    if not lean:
        raise SystemExit("Select Lean on PATH or set LEAN to the executable")
    subprocess.run([lean, "--version"], check=True)
    with tempfile.TemporaryDirectory() as build:
        (Path(build) / "Generated.lean").write_text(regexp_model())
        (Path(build) / "Effects.lean").write_text(effects_model())
        env = dict(os.environ, LEAN_PATH=build)
        flags = [lean, "-j2", "-DwarningAsError=true"]
        for folder, modules, required in [
            (
                "positions",
                POSITIONS,
                {
                    "Glushkov.language_correct",
                    "Ada.Regexp_Effects.respects",
                    "Ada.Regexp_Effects.advance_eq",
                    "Ada.Regexp_Effects.language_correct",
                    "Ada.Regexp_Sequences.active_eq",
                    "Ada.Regexp_Sequences.test_eq",
                    "Ada.Regexp_Sequences.step_eq",
                    "Ada.Regexp_Sequences.run_eq",
                    "Ada.Regexp_Sequences.language_correct",
                    "Ada.reached_sequences",
                    "Ada.language_sequences",
                    "Ada.project_pointwise",
                    "Ada.language_pointwise",
                    "Ada.language_correct",
                    "Ada.language_eq",
                    "Ada.lemma_step",
                },
            ),
            ("ordered", ORDERED, REQUIRED),
        ]:
            directory = HERE / folder
            for name in modules:
                subprocess.run(
                    [*flags, "-o", f"{build}/{name}.olean", f"{name}.lean"],
                    cwd=build if name in GENERATED else directory,
                    env=env,
                    check=True,
                )
            result = subprocess.run(
                [*flags, "Audit.lean"],
                cwd=directory,
                env=env,
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
            )
            if result.returncode:
                raise SystemExit(result.stdout or f"Audit failed in {folder}")
            audit(directory, required, result.stdout)
        if args.replay:
            trace = subprocess.check_output([args.replay])
            subprocess.run(
                [*flags, "--run", "Replay.lean"], cwd=HERE, env=env, input=trace, check=True
            )


if __name__ == "__main__":
    main()

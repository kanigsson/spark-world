"""Check the sequence translation and its proof on private copies of the model."""

import os
from pathlib import Path
import shutil
import subprocess
import tempfile

from check import HERE, POSITIONS, export_command


def main():
    lean = shutil.which(os.environ.get("LEAN", "lean"))
    if not lean:
        raise SystemExit("Select Lean on PATH or set LEAN")
    with tempfile.TemporaryDirectory() as directory:
        build = Path(directory)
        src = build / "src"
        shutil.copytree(HERE.parent / "src", src)
        for project in ("spark_patterns.gpr", "sparklib.gpr"):
            shutil.copy(HERE.parent / project, build)

        def compile_module(name, error=None):
            result = subprocess.run(
                [
                    lean,
                    "-j2",
                    "-DwarningAsError=true",
                    "-o",
                    build / f"{name}.olean",
                    f"{name}.lean",
                ],
                cwd=build if name == "Effects" else HERE / "positions",
                env=dict(os.environ, LEAN_PATH=directory),
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
            )
            if error is None:
                if result.returncode:
                    raise SystemExit(result.stdout)
            elif result.returncode != 1 or error not in result.stdout:
                raise SystemExit(f"Expected {error} in {name}, got {result.stdout}")

        command = export_command(build)
        effects = build / "Effects.lean"
        baseline = subprocess.check_output(command, text=True)
        effects.write_text(baseline)
        for name in POSITIONS:
            compile_module(name)

        def mutate(spec, old, new):
            original = spec.read_text()
            if original.count(old) != 1:
                raise SystemExit(f"Cannot locate {old!r}")
            spec.write_text(original.replace(old, new))
            try:
                return subprocess.run(command, text=True, capture_output=True)
            finally:
                spec.write_text(original)

        # Unsafe reads and nondecreasing recursion must prevent emission.
        sequences = src / "regexp_sequences.ads"
        for old, new, error in [
            ("I < Bits.Length (A)", "I <= Bits.Length (A)", "unproved Get bounds"),
            (
                "Build_Row (Code, A, Text, N, I - 1)",
                "Build_Row (Code, A, Text, N, I + 1)",
                "unproved recursive decrease",
            ),
        ]:
            result = mutate(sequences, old, new)
            if result.returncode != 1 or result.stdout or error not in result.stderr:
                raise SystemExit(f"Expected {error} for {new!r}, got {result.stderr}")

        # These edits are safe and terminating. Each must change the export
        # and fail the corresponding proof against the independent model.
        def reject_edit(spec, old, new, proof, error):
            result = mutate(spec, old, new)
            if result.returncode:
                raise SystemExit(result.stderr)
            if result.stdout == baseline:
                raise SystemExit(f"Ignored change to {old!r}")
            effects.write_text(result.stdout)
            compile_module("Effects")
            if proof == "SequencesProof":
                compile_module("EffectsProof")
            compile_module(proof, error)

        for old, new, error in [
            (
                "I < Bits.Length (A)",
                "I > 0 and then I < Bits.Length (A)",
                "omega could not prove",
            ),
            ("Max (I, Child.Through)", "I", "r.Through'"),
            ("then [False]", "then [True]", "unsolved goals"),
            (
                "Reached (Code, Text, N - 1), Text, N",
                "Reached (Code, Text, N - 1), Text, N + 1",
                "Build_Row ts (Reached",
            ),
        ]:
            reject_edit(sequences, old, new, "SequencesProof", error)

        reject_edit(
            src / "regexp_effects.ads",
            "X.Nullable and Y.First",
            "Y.Nullable and Y.First",
            "EffectsProof",
            "unsolved goals",
        )
        print("Checked sequence export, safety, termination and semantic mutations")


if __name__ == "__main__":
    main()

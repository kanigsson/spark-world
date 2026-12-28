"""Negative tests on private copies of the SPARK model."""

import os
from pathlib import Path
import shutil
import subprocess
import tempfile

from check import HERE, POSITIONS
from export import SRC, generate


def main():
    lean = shutil.which(os.environ.get("LEAN", "lean"))
    if not lean:
        raise SystemExit("Select Lean on PATH or set LEAN")
    with tempfile.TemporaryDirectory() as directory:
        build = Path(directory)
        src = build / "src"
        shutil.copytree(SRC, src)
        spec = src / "regexp_positions.ads"
        body = src / "regexp_positions.adb"
        original = {spec: spec.read_text(), body: body.read_text()}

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
                cwd=build if name == "Generated" else HERE / "positions",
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

        generated = build / "Generated.lean"
        baseline = generate(src)
        generated.write_text(baseline)
        for name in POSITIONS:
            compile_module(name)

        def mutate(old, new, file=spec):
            if original[file].count(old) != 1:
                raise SystemExit(f"Cannot locate {old!r}")
            file.write_text(original[file].replace(old, new, 1))
            try:
                output = generate(src)
            finally:
                file.write_text(original[file])
            if output == baseline:
                raise SystemExit(f"Ignored change to {old!r}")
            generated.write_text(output)

        for old, new in [
            ("Width        : constant := 64", "Width : constant := 32"),
            ("N <= Text'Length", "N < Text'Length"),
            ("for all J in Bit => Letters", "for some J in Bit => Letters"),
            ("Decreases => N", "Decreases => N + 1"),
            (
                "for all B in A'Range =>\n             Identical (Move",
                "for all B in Bit => Identical (Move",
            ),
            ("function One (", "pragma Precondition (False); function One ("),
        ]:
            try:
                mutate(old, new)
            except ValueError:
                continue
            raise SystemExit(f"Unexpectedly accepted {new!r}")

        for old, new in [
            ("Text'First + (N - 1)", "(Text'First + N) - 1"),
            ("Text'First + (N - 1)", "Text'First + (N - 2)"),
            ("Code (B * Width + J).Op", "Code (B * Width).Op"),
            (
                "B * Width + J in Code'Range\n       and then Code (B * Width + J).Op = Letter",
                "(B * Width + J in Code'Range and Code (B * Width + J).Op = Letter)",
            ),
            ("Reached (Code, Text, Text'Length)", "Reached (Code, Text, 1)"),
            ("Decreases => N", "Increases => N"),
        ]:
            mutate(old, new)
            compile_module("Generated", "omega could not prove")

        mutate(
            "Subprogram_Variant => (Increases => Offset);\n\n   function Denotation",
            "Subprogram_Variant => (Decreases => Offset);\n\n   function Denotation",
            body,
        )
        compile_module("Generated", "omega could not prove")

        # Valid arithmetic and total recursion alone do not suffice.
        mutate("Y.Nullable and X.Marked_Last", "X.Nullable and X.Marked_Last")
        compile_module("Generated")
        compile_module("Correspondence", "y.nullable")
        print("Checked export, safety, termination and semantic mutations")


if __name__ == "__main__":
    main()

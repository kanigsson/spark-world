"""Translation and negative tests on private copies of the SPARK model."""

import os
from pathlib import Path
import shutil
import subprocess
import tempfile

from check import GENERATED, HERE, POSITIONS, SRC, effects_model, regexp_model
from export import generate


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
                cwd=build if name in GENERATED else HERE / "positions",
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
        baseline = regexp_model(src)
        generated.write_text(baseline)
        for project in ("spark_patterns.gpr", "sparklib.gpr"):
            shutil.copy(HERE.parent / project, build)
        effects = build / "Effects.lean"
        effects.write_text(effects_model(build))
        for name in POSITIONS:
            compile_module(name)

        # Exercise the public interface on an independent package. A ghost
        # lemma becomes a goal that can be proved directly on the export.
        sample = build / "counter.ads"
        sample.write_text(
            """package Counter with SPARK_Mode is
   Limit : constant := 12;
   subtype Count is Natural range 0 .. Limit;
   type Reading is record
      Amount : Count;
      Valid : Boolean;
   end record;
   function Tick (Item : Count) return Reading is ((Item + 1, True))
     with Pre => Item < Limit;
   procedure Progress (Item : Count)
     with Ghost, Pre => Item < Limit, Post => Tick (Item).Amount > Item;
   procedure All_Valid with Ghost,
     Post => (for all K in Count => (if K < Limit then Tick (K).Valid else True));
   function Unselected return Integer is (-1);
end Counter;
"""
        )
        output = generate([f"{sample}:Progress", f"{sample}:All_Valid"])
        if "Unselected" in output:
            raise SystemExit("Export leaked an unrelated declaration")
        generated.write_text(
            output
            + """
theorem progress : Ada.Progress := by
  intro item bound ready
  simp [Ada.Tick, Ada.add]

theorem valid : Ada.All_Valid := by
  intro k bound
  simp [Ada.Tick]
"""
        )
        compile_module("Generated")
        original_sample = sample.read_text()
        sample.write_text(original_sample.replace("Item + 1", "Item + 2"))
        generated.write_text(generate([f"{sample}:Progress"]))
        compile_module("Generated", "omega could not prove")

        # A false lemma must remain a proposition to prove.
        sample.write_text(original_sample.replace("Amount > Item", "Amount = Item"))
        generated.write_text(
            generate([f"{sample}:Progress"])
            + """
theorem counterexample : ¬ Ada.Progress := by
  intro bad
  have h := bad 0 (by decide) (by decide)
  contradiction
"""
        )
        compile_module("Generated")

        def mutate(old, new, file=spec):
            if original[file].count(old) != 1:
                raise SystemExit(f"Cannot locate {old!r}")
            file.write_text(original[file].replace(old, new, 1))
            try:
                output = regexp_model(src)
            finally:
                file.write_text(original[file])
            if output == baseline:
                raise SystemExit(f"Ignored change to {old!r}")
            generated.write_text(output)

        for old, new in [
            ("Width        : constant := 64", "Width : constant := 0"),
            ("Subprogram_Variant => (Decreases => N)", "Inline"),
            ("is (X = Y)", "is (X = X)"),
            ("for all J in Bit => Letters", "for some J in Bit => Letters"),
            ("Decreases => N", "Decreases => N + 1"),
            (
                "for all B in A'Range =>\n             Identical (Move",
                "for all B in Bit => Identical (Move",
            ),
            ("for all I in X'Range", "for all I in Y'Range"),
        ]:
            try:
                mutate(old, new)
            except ValueError:
                continue
            raise SystemExit(f"Unexpectedly accepted {new!r}")

        for old, new in [
            ("N <= Text'Length", "N < Text'Length"),
            ("function One (", "pragma Precondition (False); function One ("),
            ("Post => Fits (Code, Move'Result)", "Post => True"),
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

        # A different representable width is a legal export. The wrapper
        # still expects the fixed width of the independent packed model.
        mutate("Width        : constant := 64", "Width : constant := 32")
        compile_module("Generated")
        compile_module("Correspondence", "error")

        # Valid arithmetic and total recursion alone do not suffice.
        mutate("Y.Nullable and X.Marked_Last", "X.Nullable and X.Marked_Last")
        compile_module("Generated")
        compile_module("Correspondence", "y.nullable")

        # Each edit is safe and terminating, but changes the sequence
        # semantics. The independent proof must reject every one.
        sequences = src / "regexp_sequences.ads"
        model = sequences.read_text()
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
            if model.count(old) != 1:
                raise SystemExit(f"Cannot locate {old!r}")
            sequences.write_text(model.replace(old, new))
            effects.write_text(effects_model(build))
            compile_module("Effects")
            compile_module("SequencesProof", error)
        sequences.write_text(model)

        # The wrong nullable operand still gives a total Boolean equation.
        # The proof against the independent interpretation must detect it.
        point = src / "regexp_effects.ads"
        point.write_text(
            point.read_text().replace("X.Nullable and Y.First", "Y.Nullable and Y.First")
        )
        effects.write_text(effects_model(build))
        compile_module("Effects")
        compile_module("EffectsProof", "unsolved goals")

        print("Checked export, safety, termination and semantic mutations")


if __name__ == "__main__":
    main()

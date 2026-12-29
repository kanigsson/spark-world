# Checking the pattern proofs

Run these commands from `libs/spark_patterns`. Use Lean 4, Python 3.10 or
newer with Libadalang, and the project's GNATprove installation. Set
`LEAN` and `LEAN_PYTHON` to select the executables.

| Command | What it checks |
| --- | --- |
| `make prove` | SPARK implementation contracts and agreement of the packed and sequence models |
| `make prove-lean` | Fresh translation of the sequence model, both Lean proof developments and their axiom reports |
| `make test-bridge` | The Lean checks plus replay of Ada traces for both engines |
| `make test-export` | Rejection of unsafe, nonterminating and semantically incorrect edits to private copies of the model |

## Regexp

[check.py](check.py) invokes [spark_to_lean](../../../experiments/spark_to_lean/README.md)
with a single root, [Regexp_Sequences.Language](../src/regexp_sequences.ads).
The translator follows dependencies through the grammar traversal, frontier
construction, input fold and [effect algebra](../src/regexp_effects.ads).
To inspect exactly what the proof imports, run the following command with
the same Python interpreter.

```sh
python3 -B ../../experiments/spark_to_lean/translate.py -P spark_patterns.gpr \
  src/regexp_sequences.ads:Language
```

The driver writes the result to `Effects.lean` in a temporary directory.
[SequencesProof.lean](positions/SequencesProof.lean) relates those definitions
to an independent Lean model and proves whole-string language correctness.
[Packed.lean](positions/Packed.lean) is part of that handwritten model.
It has no dependency on the Ada sources or the generated definitions.

GNATprove checks the [correspondence](../src/regexp_sequences-packed.ads)
between the packed SPARK matcher and the sequence model, including
construction of the input sequences. The link between the SPARK equations
and their Lean translation relies on Libadalang and the translator.
No proof imports a replay result. See the [position proof](positions/README.md)
and [translator guide](../../../experiments/spark_to_lean/guide.html#regexp)
for the details and assumptions.

## Regpat

The [ordered proof](ordered/README.md) covers preferred matches and
captures. Its correspondence with the SPARK engine is manual.
[Replay.lean](Replay.lean) checks the search traces as well as the answers.

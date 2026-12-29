# Exporting a SPARK model to Lean

The [standalone HTML guide](../docs/spark-to-lean.html) includes a worked
lemma proof and side-by-side Ada and Lean declarations for the Regexp
example at commit `3b9bfa1`.

The project checks two exports. The original exporter below reads the
packed token model. The general [spark_to_lean](../../../experiments/spark_to_lean/README.md)
translator reads [Regexp_Effects](../src/regexp_effects.ads) and
[Regexp_Sequences](../src/regexp_sequences.ads) into one module,
`Effects.lean`. The two sets of roots live in [check.py](check.py).
The single sequence root is `Regexp_Sequences.Language`. Its dependencies
include `Reached`, `Build_Row`, the recursive grammar traversal and all
nine effect operations. GNATprove checks SPARK legality. Before emitting
the module, Lean checks the big-integer subtype predicates, both bounds
of each read and termination of all three recursive functions.
Separately, `make prove` uses GNATprove to check the SPARK models from
parsed tokens through whole-string acceptance. The [ghost proof](../src/regexp_sequences-packed.adb)
constructs the input sequences and proves agreement at every valid prefix.
The sequence export has no dependency on this proof or its encoders.
Run `make prove-lean` from `libs/spark_patterns` to check both
models, or `make test-bridge` to replay the Ada traces as well. See the
[position proofs](positions/README.md) for the exact correspondence.

## Packed model

Give [export.py](export.py) one or more `FILE:NAME` arguments. Each names a
unique declaration in a package's visible part or body. Libadalang resolves
references using the Ada files in the selected directories. The exporter
follows dependencies, including separate completions, and writes a Lean
module to standard output. No signatures or translations go in the list.

For example, from `libs/spark_patterns`, with Lean 4 and Python 3.10 or
newer with Libadalang on the path, run

```sh
build=$(mktemp -d)
python3 -B lean/export.py src/regexp_positions.ads:Language \
    src/regexp_positions.adb:Lemma_Step > "$build/Generated.lean"
(cd lean/positions && lean -DwarningAsError=true -o "$build/Ada.olean" Ada.lean)
(cd "$build" && LEAN_PATH="$build" lean -DwarningAsError=true -o Generated.olean Generated.lean)
```

The Lean build is part of the translation check. Python can emit a module
whose safety or termination obligations fail. Only use a successful build.
[check.py](check.py) selects the two roots above for `make prove-lean`
and checks the [Regexp wrapper](positions/Correspondence.lean) and the
[independent Regpat proof](ordered/README.md).

## Lemmas

An input-only ghost procedure with a postcondition becomes a definition
of type `Prop`. Its arguments are universally quantified. Subtype bounds
and preconditions become premises. All postconditions become conclusions.
For example, the [SPARK step lemma](../src/regexp_positions.adb) says
that, given a frontier equal to the result after the first N−1 bytes,
advancing it by the next byte gives the result after N bytes. The wrapper
proves `theorem lemma_step : Lemma_Step` directly by unfolding the
recurrence. Changing the Ada contract changes the goal.

Keep proofs in a separate module importing `Generated`. One can work
directly on the definitions, as in the counter example in
[test_export.py](test_export.py), or prove an equivalence with a native
Lean model and transfer its theorems, as for [Regexp](positions/README.md).
When adding a required proof to this project, include its name in the
audit. Merely compiling a proposition supplies no proof of it.
GNATprove receives no result from this workflow.

## Supported fragment and checks

The prototype assumes well-formed, pure SPARK model declarations, the
standard 32-bit Integer target and 8-bit Character. Libadalang,
[spark.py](spark.py), [export.py](export.py) and the representation in
[Ada.lean](positions/Ada.lean) are part of the trusted boundary.

* The reader handles simple enumerations, plain records, named numbers,
  constants, and static nonnegative subranges of Natural or Positive.
  Record aggregates are positional. Scalar parameters have range premises.
  Results and record fields carry proofs of their ranges.
* Fixed arrays use a zero-based named index subtype and a finite function.
  Unconstrained one-dimensional arrays and String retain both signed bounds
  and a list of elements, including for null ranges. Every indexing operation
  needs a proof. Fixed aggregates support individual indices and `others`.
  Iterated aggregates use a nonempty increasing range. Array elements must
  have a supported definite representation without a separate scalar check.
* Supported expressions include positional calls, field selection, local
  constants, conditionals, enumeration cases, Boolean operations, comparisons,
  range and enumeration membership, and array attributes. Short-circuit
  operands can use earlier guards. Contracts also support universal
  quantification over a named scalar subtype or an array range.
* Addition and multiplication require overflow proofs. Subtraction requires
  ordered operands, even where Ada would allow a negative intermediate.
  Division and `mod` require a statically positive divisor. Character
  positions, power-of-two modular types, bitwise operations and modular
  exponentiation cover packed byte membership.
* Preconditions are checked at each call. Ordinary and static aspects and
  adjacent contract pragmas contribute to the specification. An expression
  function with postconditions returns a value with a proof of them.
  A direct recursive call needs a single scalar `Subprogram_Variant`.
  Lean checks decrease of the parameter or of Integer'Last minus the
  increasing parameter.
* For functions with imperative bodies the exporter reads only the contract.
  It requires a defining equation for the result, every field or every array
  index. For an unconstrained array it also generates a proof that the
  remaining postconditions determine both bounds. A `Logical_Equal`
  annotation permits equality only after checking the expression compares
  the whole value, including the bounds of unconstrained arrays. GNATprove
  remains responsible for relating these contracts to the implementation.

Unsupported declarations or expressions can fail during export, and the
small arithmetic tactic can fail on valid code. There is no translation of
imperative control flow, mutable procedure parameters, general signed
arithmetic, arbitrary relational specifications or mutual recursion.

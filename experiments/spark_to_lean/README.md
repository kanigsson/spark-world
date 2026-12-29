# SPARK to Lean

Export expression functions, ghost procedure contracts and their transitive
dependencies. The [illustrated guide](guide.html) walks through the
examples, the accepted fragment and the trust assumptions.

The supported types are `Standard.Boolean`, enumerations with identifier
literals, plain records, SPARKlib big integers and infinite sequences, and
power-of-two modular types.
The translator follows field types, resolves record aggregates and requires
structural equality. A delta aggregate such as
`(S with delta Enabled => False)` updates direct fields of a plain record.
Grouped choices are allowed. Nested update paths are excluded.

A `declare` expression becomes a sequence of Lean `let` bindings. Each local
declaration must initialize one plain constant of a supported type. The
translator checks every initializer, including those of unused constants.

A `case` expression on an enumeration (including Boolean) maps to a Lean
`match`. Choices may be individual literals, grouped literals or `others`.
The translator checks every arm, including unreachable ones.

`Big_Integer` and `Valid_Big_Integer` map to Lean `Int`. We assume every
big integer is valid. The model supports integer literals, comparisons,
unary and binary signs, multiplication, `abs`, `Min` and `Max`. It excludes
bounded signed integers, conversions, `Big_Natural`, `Big_Positive`, division,
remainders and exponentiation.

The translator maps instances of `SPARK.Containers.Functional.Infinite_Sequences`
to Lean lists. Use default element equality and comparators. The translator
supports positional aggregates (`[]`, `[X, Y]`), `Empty_Sequence`, append-only
`Add`, `Length`, `First`, `Last`, `=` and `/=`. The operators `<=` and `<` test
prefix and strict prefix respectively. Use `Sequence'([X, Y])` when an
equality needs an explicit type for Libadalang to resolve the aggregate.
Indexing and positional updates require preconditions.

A modular type with modulus `2 ** N` maps to `BitVec N`. Write the modulus
as a power of two with a positive literal exponent or directly as a literal.
Addition, subtraction, negation and multiplication wrap. Comparisons are
unsigned. Bitwise `and`, `or`, `xor` and `not` preserve the width. Literals
must fit. Narrowing, conversions, division and remainders are excluded.

Use Python 3.10+ with Libadalang, a matching GNAT and GNATprove installation
with SPARKlib, and Lean 4. GPR must find `sparklib_internal.gpr` for the
examples and `sparklib_light_internal.gpr` for the light profile test.
The translator invokes GNATprove in SPARK legality mode. Run these commands
from this directory.

```sh
make prove
make test
make flow
```

`make prove` builds the generated modules and checks the [Boolean switch
proof](example/Proof.lean), [signal proof](example/SignalsProof.lean),
[distance proof](example/OffsetsProof.lean), [append proof](example/HistoriesProof.lean),
[wraparound proof](example/CountersProof.lean) and
[traffic-light history proof](example/CyclesProof.lean).
`make flow` runs GNATprove flow analysis on the examples.
Set `PYTHON`, `LEAN` and `GNATPROVE` in an untracked
`local.mk` to select tools.

For a different entry point, pass the GPR project and a case-insensitive
subprogram name in a project source. The file path is relative to the current
directory. The first command exports a function without its callers. The
other commands export lemmas.

```sh
python3 -B translate.py -P example/demo.gpr example/switches.ads:Output
python3 -B translate.py -P example/demo.gpr example/signals.ads:Lemma_Disabled
python3 -B translate.py -P example/demo.gpr example/offsets.ads:Lemma_Distance
python3 -B translate.py -P example/demo.gpr example/histories.ads:Lemma_Append
python3 -B translate.py -P example/demo.gpr example/counters.ads:Lemma_Wrap
python3 -B translate.py -P example/demo.gpr example/cycles.ads:Lemma_Advance
```

Pass several `FILE:NAME` arguments to export a single Lean module. Shared types
and functions appear once. Every selected root must pass all checks.

Success writes Lean definitions to standard output. A procedure produces a
`Prop` to prove separately. Failure returns nonzero and reports the problem
on standard error. No result is imported into GNATprove.

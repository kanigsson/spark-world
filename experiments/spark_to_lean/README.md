# SPARK to Lean

Export expression functions, ghost procedure contracts and their transitive
dependencies. The [illustrated guide](guide.html) walks through the
examples, the accepted fragment and the trust assumptions.

The supported types are `Standard.Boolean`, `Standard.Character`, enumerations
with identifier literals, plain records, SPARKlib big integers and infinite
sequences, and power-of-two modular types.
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
incoming big integer is valid. `Big_Natural` maps to `Nat` and `Big_Positive`
to `{ n : Nat // 0 < n }`. Lean checks narrowing at arguments, results,
constant initializers, record fields, sequence elements, conversions and
qualifications. For example, a natural `N` can be passed to a positive
formal inside a branch where `N > 0`. Subtraction always uses `Int`,
so `N - 1` at zero cannot silently become zero. The supported arithmetic
includes signs, addition, subtraction, multiplication, `Min`, `Max` and
`abs`. Division, remainders and exponentiation remain excluded.

`Standard.Character` maps to `Fin 256` in enumeration order. Supported
operations include character literals, equality, ordering, case expressions
and `To_Big_Integer (Character'Pos (C))`. The last form converts the
ordinal to a mathematical integer. General bounded signed arithmetic,
wide characters and strings remain excluded. See the
[example with one-based character reads](guide.html#character-proof).

The translator maps instances of `SPARK.Containers.Functional.Infinite_Sequences`
to Lean lists. Use default element equality and comparators. The translator
supports positional aggregates (`[]`, `[X, Y]`), `Empty_Sequence`, append-only
`Add`, `Length`, `First`, `Last`, `=` and `/=`. The operators `<=` and `<` test
prefix and strict prefix respectively. Use `Sequence'([X, Y])` when an
equality needs an explicit type for Libadalang to resolve the aggregate.
Positional updates remain outside the fragment.

Use `(for all I in S => P (I))` or `(for some I in S => P (I))` to quantify
over the positions of a sequence. The binder ranges over `Fin s.length` in
Lean. Its SPARK value is the zero-based index plus one, so `Get (S, I)`
needs no extra guard. An empty sequence makes the universal true and the
existential false. Only plain forward index iteration is supported.
See the [index quantifier example](guide.html#indices).

A read with `Get (S, I)` is accepted when Lean can prove
`1 ≤ I ∧ I ≤ Length (S)` at the call. For example,
`Length (S) > 0 and then Get (S, 1)` is safe for a sequence of bits.
Ordinary `and` supplies no guard. A lemma’s premise may justify reads
in its conclusion. Functions must still be total on their own.
See the [guarded reads guide](guide.html#access) for an interactive
example, the exact proof obligations and the limits of automation.

A modular type with modulus `2 ** N` maps to `BitVec N`. Write the modulus
as a power of two with a positive literal exponent or directly as a literal.
Addition, subtraction, negation and multiplication wrap. Comparisons are
unsigned. Bitwise `and`, `or`, `xor` and `not` preserve the width. Literals
must fit. Narrowing, conversions, division and remainders are excluded.

A directly recursive expression function needs one numeric
`Subprogram_Variant` aspect. Big integers support `Decreases` only.
Modular integers, enumerations, Character and Boolean support both directions.
Lean checks that a big-integer measure is nonnegative on entry, including
at the base case. For an unrestricted big integer `N`, a countdown can use
`Decreases => Max (N, 0)` and recur at `N - 1` only while `N > 0`.
Every recursive call must strictly lower the natural-number rank.
The [recursion guide](guide.html#recursion) explains the ranks, wraparound
and proof automation. Mutual recursion, structural and multi-component
variants, and function preconditions and postconditions are excluded.

Use Python 3.10+ with Libadalang, a matching GNAT and GNATprove installation
with SPARKlib, and Lean 4. GPR must find `sparklib_internal.gpr` for the
examples and `sparklib_light_internal.gpr` for the light profile test.
The translator invokes GNATprove in SPARK legality mode with
`--subdirs=spark_to_lean` to preserve existing proof results. If the export
contains a read, narrowing proof, quantifier or recursion, it also runs Lean on the
whole module before printing it.
Set the `LEAN` environment variable for direct invocations if needed.
Run these commands from this directory.

```sh
make prove
make test
make flow
```

`make prove` builds the generated modules and checks the [Boolean switch
proof](example/Proof.lean), [signal proof](example/SignalsProof.lean),
[distance proof](example/OffsetsProof.lean), [append proof](example/HistoriesProof.lean),
[wraparound proof](example/CountersProof.lean),
[traffic-light history proof](example/CyclesProof.lean),
[guarded read proofs](example/LookupsProof.lean),
[index quantifier proofs](example/IndicesProof.lean),
[character proof](example/CharactersProof.lean) and
[recursion proofs](example/RecursionProof.lean).
`make flow` runs GNATprove flow analysis on the examples.
Set `PYTHON`, `LEAN` and `GNATPROVE` in an untracked
`local.mk` to select tools.

For a different entry point, pass the GPR project and a case-insensitive
subprogram name in a project source. The file path is relative to the current
directory. The first command exports a function without its callers. The
last exports two recursive functions together. The others export lemmas.

```sh
python3 -B translate.py -P example/demo.gpr example/switches.ads:Output
python3 -B translate.py -P example/demo.gpr example/signals.ads:Lemma_Disabled
python3 -B translate.py -P example/demo.gpr example/offsets.ads:Lemma_Distance
python3 -B translate.py -P example/demo.gpr example/histories.ads:Lemma_Append
python3 -B translate.py -P example/demo.gpr example/counters.ads:Lemma_Wrap
python3 -B translate.py -P example/demo.gpr example/cycles.ads:Lemma_Advance
python3 -B translate.py -P example/demo.gpr example/lookups.ads:Lemma_Read
python3 -B translate.py -P example/demo.gpr example/characters.ads:Lemma_Read
python3 -B translate.py -P example/demo.gpr example/recursion.ads:Any_Set example/recursion.ads:Remaining
```

Pass several `FILE:NAME` arguments to export a single Lean module. Shared types
and functions appear once. Every selected root must pass all checks.

Success writes Lean definitions to standard output. A procedure produces a
`Prop` to prove separately. Failure returns nonzero and reports the problem
on standard error. No result is imported into GNATprove.

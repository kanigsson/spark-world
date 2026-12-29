# Position automata for Regexp

[`Glushkov.language_correct`](Packed.lean) proves whole-string equivalence
for every list of input letters. The left side evaluates the frontier a
word at a time. The right side interprets the parsed tokens directly as
languages using union, concatenation and finite Kleene closure. Empty code
has GNAT's special meaning of accepting every input.

[`Ada.language_correct`](Correspondence.lean) proves this result for the
equations exported from SPARK. [`Ada.language_eq`](Correspondence.lean)
is the intermediate equality with the native Lean computation.

## Checking the export and replay

From `libs/spark_patterns`, run `make prove-lean` with
`lean` on `PATH` or `LEAN` set to its executable. This proof was checked
with Lean 4.37.1. Use Python 3.10 or newer with Libadalang installed.
Set `LEAN_PYTHON` on the make command line or in `local.mk` to select
the interpreter. The driver exports the current Ada sources and rebuilds
all modules in a temporary directory. It treats warnings as errors and
checks the reported axiom dependencies of 33 position theorems.
[Audit.lean](Audit.lean) also exercises the position at the start
of the second chunk and proves why reusing one leaf position in both
factors of a concatenation is unsound.

`make test-bridge` also runs [Replay.lean](../Replay.lean) on
[an Ada trace](../../tests/spark_regpat-model_traces.adb). Each record
pairs the actual `Match` result with the symbols emitted by `Parse` and
the input bytes. A letter can be tested only at bytes in this word, so
the trace sends just that restriction of its byte predicate. Replay
checks both the native and sequence computations on the resulting word,
including for a letter at position 64. This exercises the mapping on finite
inputs.

## Proof structure

1. [Position](Position.lean) defines ordinary languages and a separate path
   model. An empty path requires `nullable`. A nonempty path starts in
   `first`, follows edges, ends in `last` and consumes one letter per
   position. Equal byte predicates may label different positions.
2. [PathAlgebra](PathAlgebra.lean) proves `Expr.path_language` in both
   directions. Sibling position sets are disjoint. A product path can
   cross from left to right only once. A loop path splits at added edges
   into complete child runs. Empty factors are allowed, including in plus.
3. [Projection](Projection.lean) proves `Expr.projects` for **any** active
   set `A`. The fold computes nullable and first, whether `A` intersects
   last, and the exact image of `A` under follow. [Frontier](Frontier.lean)
   proves the path invariant after each letter, starting with `{0}`.
4. [Tokens](Tokens.lean) proves the grammar fold commutes with both the
   language and effect interpretations. `indexed_denote` derives distinct
   positive positions from the disjoint intervals occupied by the sum and
   the current term. `consumes_all` excludes early return at the root
   whenever every token prefix has nonnegative group depth.
5. [Packed](Packed.lean) proves `project_fields` for each chunk and
   `reached_bit` for every individual bit. `reached_succ` gives the
   prefix recurrence used by SPARK. The final theorem composes these results.

## Total effect algebra

[Regexp_Effects](../../src/regexp_effects.ads) describes one output position
at a time. Fix the incoming frontier and an output index `j`. The fields
`First` and `Targets` say whether their respective sets contain `j`.
`Nullable` and `Marked_Last` summarize the entire fragment. For a leaf at
position `i`, the two inputs are `j = i` and the incoming bit at `i`.
For example, joining two fragments adds the right fragment's first
positions to the targets exactly when the left has a marked last position.

The general [translator](../../../../experiments/spark_to_lean/README.md)
exports nine effect functions and the existing multiplier enumeration
alongside the sequence operations below.
[EffectsProof.lean](EffectsProof.lean) proves that observing the native
effect at any index commutes with every grammar operation. The frontier can
be arbitrary. Reusing the native token traversal, label tests and input fold,
`Ada.Regexp_Effects.language_correct` proves the resulting acceptance test
against the independent language interpretation, including the empty-code rule.

[Correspondence.lean](Correspondence.lean) connects both exports.
`Ada.project_pointwise` compares all four fields at every bit of a packed
projection. `Ada.language_pointwise` proves identical answers for all words.
On the Ada side, `make prove` checks [Regexp_Effects.Packed](../../src/regexp_effects-packed.ads)
against the public packed operations. The ghost child
[Lemma_Project](../../src/regexp_positions-lemma_project.adb) uses the
private contract of `Leaf` to relate a letter to its one-position effect.
The matcher has no dependency on either ghost unit.

## Sequences and the packed matcher

[Regexp_Sequences](../../src/regexp_sequences.ads) models the data that
the pointwise equations consume. All reads use the same SPARKlib
`Infinite_Sequences.Get` contract. A failed bound in a guard skips the read
and returns false. Lean checks the bounds at every call in the export.

| Data | Sequence interpretation |
| --- | --- |
| Parsed code | Token `i` occupies slot `i`, starting at one. Only `Letter` consumes a byte. The other tokens still occupy positions. |
| Byte set | Character `c` occupies Boolean slot `Character'Pos (c) + 1`. Missing bits are false. |
| Frontier | Position `i` occupies Boolean slot `i + 1`. The initial sequence is `[True]`. Missing bits are false. |
| Text | Slot `n` holds the nth input character, independent of the Ada string's lower bound. |

For example, a letter at position 64 is token 64, frontier slot 65 and bit
zero in packed chunk one. The final sequence row needs no word padding.
The text is a sequence of Ada characters. Both Lean models use
`List (Fin 256)` directly. Offsets, output positions and prefix lengths
are `Big_Natural` values, represented as `Nat`. A one-based input position
in `Next_At` and `Build_Row` is a `Big_Positive`. Its lower bound is part
of the type, and the guard checks the upper bound before the read.

The general translator follows the dependencies of a single SPARK
expression function, `Regexp_Sequences.Language`. Three recursive functions
do the work. [SequencesProof.lean](SequencesProof.lean) proves each against
the independent Lean model.

1. `Denotation` processes tokens at a fixed output position. Its variant
   is the remaining token count, bounded below by zero. At an opening
   delimiter at position `I`, the child starts with `I` tokens consumed.
   The parent resumes at `Max (I, Child.Through)`. This guarantees progress
   without a function postcondition. The proof of `denotation_eq` uses the
   child's agreement with the native traversal to prove that the maximum
   always equals `Child.Through`. Both the effect and the offset agree,
   even for unbalanced tokens.
2. `Build_Row` starts with an inactive position zero and appends one bit
   per token. Each `Next_At` uses the same incoming frontier. The theorem
   `build_row_eq` proves the exact list for any incoming frontier and any
   valid input step. Missing positions beyond the final bit read as false.
3. `Reached` starts with `[True]` at prefix zero. For a positive valid
   prefix it builds a row from the previous prefix and the current byte.
   The theorem `reached_eq` proves agreement at every position after every
   valid prefix. A prefix longer than the input yields the empty sequence,
   as proved by `reached_outside`. The type excludes negative lengths.

Finally `Language` tests acceptance on the last row, preserving the
empty-pattern rule. The theorem `language_correct` relates this exported
function to the independent language semantics for every token list and
word of bytes. This ghost model recomputes a projection per position.
The runtime matcher continues to operate on packed words.

[Correspondence.lean](Correspondence.lean) constructs a token list from
the packed export. It evaluates the exported `Pattern_Bytes.Contains`
predicate at all 256 byte values and proves decoding preserves each
symbol. `Ada.reached_sequences` and `Ada.language_sequences` then compare
the two SPARK exports on one-based code and arbitrary string origins.

### What GNATprove checks directly

[Regexp_Sequences.Packed](../../src/regexp_sequences-packed.ads) proves
the following result for every `Code` with `Code'First = 1` and every Ada
string `Text`.

```ada
Regexp_Positions.Language (Code, Text)
  = Regexp_Sequences.Language (Encode_Code (Code), Encode_Text (Text))
```

The [ghost proof](../../src/regexp_sequences-packed.adb) constructs both
sequences. `Same_Code` requires one-based code, equal lengths and tokens
that agree on the operation, multiplier and membership of every byte.
`Encode_Code` copies the operation and multiplier and tabulates all 256
byte membership tests for each token. `Same_Text` equates input lengths
and maps slot `N` to `Text (Text'First + (N - 1))`. `Encode_Text` proves
this even for a slice ending at `Positive'Last`.

`Same_Row` requires a packed frontier of the right shape and agreement at
positions zero through the code length. This includes the start bit.
Padding bits are unconstrained. Missing sequence bits read as false.
The row can be arbitrary and the tokens need not form a balanced pattern.

For any chunk `B` in the frontier and bit `J`, let `K = B * Width + J`.
[Lemma_Project](../../src/regexp_positions-lemma_project.ads) proves that
observing the packed `Project` at bit `J` gives the sequence `Project` at
`K`. The induction on `Denotation` allows arbitrary accumulated sums and
terms. It relates all four effect fields and the returned offset `Through`.
At an opening token `I`, the child induction gives equal offsets. The
packed contract guarantees an offset of at least `I`, so the sequence
traversal's `Max (I, Child.Through)` resumes exactly where the packed
traversal does. A second induction call handles the rest of the group.

`Lemma_Step` uses this result to equate each bit of `Delta_Word` with
`Next_Bit` computed entirely from the sequence inputs. This includes output
padding positions. The rest of the proof uses only logical positions.

* `Lemma_Move` proves that `Move` and `Build_Row` preserve `Same_Row`.
  Induction on position `I` establishes a sequence of length `I + 1`
  agreeing with the packed result through position `I`. At zero the
  start bit is cleared. Each append preserves the preceding bits by the
  SPARKlib contract of `Add`.
* `Lemma_Reached` proves `Same_Row` for every prefix length from zero to
  `Text'Length`. The initial sequence `[True]` agrees with the packed
  start masks because missing bits read as false. The induction step
  applies `Lemma_Move` to the next character.
* `Lemma_Accepting` uses the projection at chunk zero, bit zero for
  corresponding rows. Both models accept empty code on every input.
  `Lemma_Language` applies this result at the full input length.

Run `make prove` in `libs/spark_patterns` to check these contracts and
termination. The SPARK proof uses the SPARKlib contracts and no result
from Lean. The independent Lean language proof starts at parsed tokens
as well. Neither proof covers the parser.

## Packed export boundary

The [exporter guide](../README.md) describes how to select declarations
and check the generated Lean module. The packed exporter takes two roots in [check.py](../check.py),
`Regexp_Positions.Language` and `Regexp_Positions.Lemma_Step`.
The exporter derives their dependencies, including the array types, the
byte-set representation and `Pattern_Bytes.Contains`, from the SPARK source.

* The expression functions define the recurrence. Four functions use
  contracts. `Leaf` specifies all four fields, `Group` equates its result
  to `Denotation`, and `Letters` and `Move` specify every output index.
  `Fits` fixes the frontier bounds. GNATprove is responsible for proving
  these contracts about the bodies. Run `make prove` separately.
* [Ada.lean](Ada.lean) supplies generic checked arithmetic and arrays.
  The exported `Fits` predicate and preconditions supply the origins of
  token streams and frontiers. Strings keep their actual bounds.
* Lean proves decrease of `N` for `Reached` and `Integer'Last - Offset` for
  `Denotation` from the corresponding `Subprogram_Variant` aspects.
  The latter returns a fragment with a proof that `Through` lies between
  `Offset` and the code length, justifying resumption after a nested group.
* [Correspondence.lean](Correspondence.lean) proves agreement of effects
  at all 64 bits, the recursive traversal including its returned position,
  every frontier update, every input prefix and the final answer. It also
  proves the exported step lemma directly. The native algebra and language
  interpretation remain independent.

The exporter is trusted and assumes valid SPARK input. The proof starts
at the live token stream. It interprets each token's byte set by its
exported membership function. No assumption passes from Lean to GNATprove.

`make test-export` mutates private copies of the sources. For example,
`(Text'First + N) - 1` can overflow before subtraction even when the
index fits. Lean rejects that export. Changing the nullable operand in
`Join` passes the range checks and fails the correspondence proof instead.

The SPARK proof also covers two direct evaluators when there is no
group or alternative. `Flat_Effect` projects one bit at a time and shows
that the recurrence reduces to a single carry across optional letters.
`Gap` justifies skipping intervals without an incoming edge or any marks.
`Advance` updates the active bits in place. With just one repeat,
`Fixed_Step` removes a required suffix letter and `Lemma_Pivot` proves
the remaining prefix and repeat test. All paths have the same
`Language` contract. No additional Lean correspondence is needed.

Both dialects enter at the same token interface. For example, the
[scanner](../../src/regexp_syntax.adb) emits a full byte set with `Once`
for glob `?` and with `Star` for glob `*`. Regular `?` attaches `Maybe` to
the preceding item. Source syntax, byte-set construction, physical layout,
storage and the concrete implementations of these SPARK contracts stay
on the Ada side. The [table proof](../../src/regexp_tables.ads) and
[public contract](../../src/spark_regexp.ads) use
`Regexp_Positions.Language` as their specification. The result concerns
Boolean acceptance. It says nothing about ordered captures or the separate
Regpat engine.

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
checks the reported axiom dependencies of sixteen position theorems.
[Audit.lean](Audit.lean) also exercises the position at the start
of the second chunk and proves why reusing one leaf position in both
factors of a concatenation is unsound.

`make test-bridge` also runs [Replay.lean](../Replay.lean) on
[an Ada trace](../../tests/spark_regpat-model_traces.adb). Each record
pairs the actual `Match` result with the symbols emitted by `Parse` and
the input bytes. A letter can be tested only at bytes in this word, so
the trace sends just that restriction of its byte predicate. Replay
checks `language` on the resulting word, including for a letter at
position 64. This exercises the mapping on finite inputs.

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

## Export boundary

[export.py](../export.py) reads the [spec](../../src/regexp_positions.ads)
and [body](../../src/regexp_positions.adb) with Libadalang. Run
`python3 -B lean/export.py` to inspect the generated module. No generated
file is checked in. The interface is deliberately closed. Changes to
supported expressions flow through automatically. A different signature,
representation, precondition or unsupported expression requires review.

* Sixteen definitions come from expression functions. Four come from
  contracts. `Leaf` specifies all four fields, `Group` equates its result
  to `Denotation`, and `Letters` and `Move` specify every output index.
  `Fits` fixes the frontier bounds. GNATprove is responsible for proving
  these contracts about the bodies. Run `make prove` separately.
* [Ada.lean](Ada.lean) represents one-based token streams, zero-based
  frontiers, 64-bit masks and strings with their own index origin. The
  target has 32-bit `Standard.Integer`. Scalars in this fragment are
  nonnegative. Addition and multiplication require an upper-bound proof.
  Subtraction requires ordered operands, even where a negative intermediate
  might be legal Ada. The only divisor is the checked constant 64.
  Indexing and calls require bounds and preconditions. Reading the string
  origin requires nonempty input, so null strings may use a normalized
  origin. Short-circuit guards supply hypotheses only on the taken path.
* The exporter reads single-parameter `Subprogram_Variant` aspects for
  recursive expressions. Lean proves decrease of `N` for `Reached` and
  `Integer'Last - Offset` for `Denotation`. The latter returns a fragment
  carrying the proof that `Through` lies between `Offset` and the code
  length. This justifies resuming after a nested group.
* [Correspondence.lean](Correspondence.lean) proves agreement of effects
  at all 64 bits, the recursive traversal including its returned position,
  every frontier update, every input prefix and the final answer. The
  native algebra and language interpretation remain independent.

The exporter and its representation choices are trusted. It assumes valid
SPARK input. The proof starts at the live token stream, with byte sets
interpreted by their `Pattern_Bytes.Contains` predicates. No theorem
validates Libadalang or the translation itself. No assumption is passed
from Lean to GNATprove.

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

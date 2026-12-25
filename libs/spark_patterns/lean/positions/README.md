# Position automata for Regexp

[`Glushkov.language_correct`](Packed.lean) proves whole-string equivalence
for every list of input letters. The left side evaluates the frontier a
word at a time. The right side interprets the parsed tokens directly as
languages using union, concatenation and finite Kleene closure. Empty code
has GNAT's special meaning of accepting every input.

## Replay

From `libs/spark_patterns`, run `make prove-lean` with
`lean` on `PATH` or `LEAN` set to its executable. This proof was checked
with Lean 4.37.1. It needs only the Lean distribution and Python's standard
library. The driver rebuilds all modules in a temporary directory, treats
warnings as errors and checks the reported axiom dependencies of eleven
theorems. [Audit.lean](Audit.lean) also exercises the position at the start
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

## Applying the theorem to SPARK

The following manual correspondence is the boundary between the proofs.
Lean does not read the Ada source or supply axioms to GNATprove.

| SPARK definition | Lean interpretation and required correspondence |
| --- | --- |
| [`Regexp_Syntax`](../../src/regexp_syntax.ads) | Use the live, one-based token prefix of a valid sentence. Each `Letter` carries its `Bytes` membership predicate and multiplier. `Close` carries the multiplier of the complete group. Other payload fields are ignored. Input lists preserve byte order. |
| [`Denotation` and `Group`](../../src/regexp_positions.adb) | `denote` counts processed tokens in `offset`. `None` is the empty language and `Epsilon` contains the empty word. `Bar` finishes a term. `Open` recurses at the next offset. `through` includes the closing token. Apply the SPARK postcondition equating `Group` with `Denotation`. |
| [`Effect` and `Project`](../../src/regexp_positions.ads) | `wordOps` uses `leaf` at the one-based token index. `Choose`, `Join` and `Multiply` correspond to union, product and the indicated multiplier. `unionIf_eq` proves that each bit of the conditional union is `x or (enabled and y)` in Ada notation. Only local indices 0 through 63 are observed. |
| `Fits`, `Start`, `Delta_Word`, `Move` and `Reached` | For `n` tokens, use chunks 0 through `n / 64`. Bit `j` in chunk `b` represents `64*b + j`. `unpack` extends a row by false. `Test` rejects zero, nonletters and out-of-range positions. Apply the SPARK contracts for `Letters` and `Move`. |
| `Accepting`, `Language` and `Simulate` | Use the final frontier at the full text length. A marked last position or a still-active start in a nullable expression accepts. The empty-code rule is applied separately. |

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
the preceding item. Source syntax, byte-set construction, machine ranges,
storage and the concrete implementations of these SPARK contracts stay
on the Ada side. The [table proof](../../src/regexp_tables.ads) and
[public contract](../../src/spark_regexp.ads) use
`Regexp_Positions.Language` as their specification. The result concerns
Boolean acceptance. It says nothing about ordered captures or the separate
Regpat engine.

# Research plan

**What does it cost to verify efficient software in SPARK, and how does that
cost change as the tools improve?** Each substantial new project should pose
a question we can answer with a proof, a measurement or a counterexample.

## What to compare

Start with one operation, a fixed public contract and a shared mathematical
model. For example, [Fast_Strings.Count](../libs/fast_strings/src/fast_strings.ads)
must count all occurrences of a byte in a string with arbitrary bounds. A
single loop and a vectorizable block reduction can meet the same contract.

For each workload, toolchain and proof budget, plot execution time against
the amount of explicit proof guidance. The **Pareto frontier** contains the
fully proved variants for which no other variant is at least as good on both
axes and better on at least one. A short loop may win on small strings while
a blocked loop earns its extra invariants on larger inputs. Show failed
attempts alongside the plot so readers can see what a larger budget buys.

Keep the measurements separate. A short proof can be expensive to discover,
and an extra invariant can make verification faster.

| Question | What to record |
| --- | --- |
| How fast is the program? | Time per operation by input size and distribution, variation across runs, peak stack and heap use |
| How much code does it take? | Executable source size, proof-only source size, counts of invariants, assertions, helper contracts and lemmas |
| How expensive is a proof run? | End-to-end GNATprove wall time and CPU time, peak memory and outcome at each budget |
| How robust is the proof? | Repeated runs, smaller budgets, small source edits and changes of toolchain |

Count the shared specification separately. Keep the source and counting
rules available for inspection. Treat annotation size as a measure of what
a maintainer reads. Measuring author effort requires separate evidence,
such as a record of attempts to repair a proof after a change.

### Distinguish tool progress from discoveries about programming

1. **Replay frozen sources.** Run the same variants on each release. Hold
   the benchmark compiler, hardware and workloads fixed when studying the
   effect of changing the proof tools.
2. **Explore new variants.** Give each toolchain the same search budget.
   Replay the union of the resulting variants on every release. A technique
   discovered with a new tool may also work with older ones.

Compare GNATprove FSF 15.0 (GCC 15.1.0), FSF 16.1 and 16.2, SPARK Pro
27.1 and dated SPARK 28w builds. Record the exact GNATprove, Why3,
solver, runtime and SPARKlib versions.
Compare complete distributions first. Isolate individual components later
where compatible. Solver steps are specific to the prover and its version.

Measure **time to a complete proof** on a quiet machine. Use the
[timing runner](../tools/research/README.md#comparing-end-to-end-time)
to run one fresh GNATprove command at a time with a fixed job count.
Compare both elapsed time and CPU consumption on the same successful
bodies, and publish coverage alongside the times. Include failed attempts
in the detailed results. Use separate flow runs to study changes that
are visible even without solver calls. Keep step budgets as a way to
probe proof robustness.

## Roadmap

### 1. Make one comparison reproducible

The [Count replay](../experiments/proof_frontiers/README.md) is the first
case. Run `make -C experiments/proof_frontiers replay` with the desired
GNATprove installations. The [first results](../experiments/proof_frontiers/RESULTS.md)
compare the single-loop body from `0d8e5a7` with the 224-byte block version
from `dcbe2de` at four Alt-Ergo budgets and the project's ordinary proof
level. Both use the same specification, ghost `Prefix_Count` and
[benchmark driver](../libs/fast_strings/bench/string_bench.adb).

Keep experimental variants separate from shipped implementations. Move
measurement scripts to `tools/research/` when more cases need them. For
each replay, follow these checks.

- Record the revision, source hashes, tool identities, switches, machine,
  workloads, repetitions and cache policy. Smoke-test each installation.
  Use fresh proof directories and disable result caches for cold runs.
- Check functional tests, run-time safety, termination and functional
  correctness. Freeze the public contract, model and trusted assumptions.
  Reject weakened guarantees, added assumptions and suppressed checks.
- Check which bodies were analyzed. In the block version, proving only
  `Count` can leave the nested `Tally` unchecked. Delete its
  `Natural (Part) <= J` invariant in a test variant and check that the
  runner still analyzes the preservation of the prefix-count equality.
- Distinguish unproved checks, timeouts, tool failures and unsupported
  configurations. Keep raw logs outside Git and commit the replay recipe
  and small result tables.

### 2. Study vectorization and proof

The [first block width experiment](../experiments/proof_frontiers/WIDTHS.md)
compares a simple counter with 128-byte and 224-byte blocks. Both block
widths required the same proof guidance. The faster choice depended on
input size. The next question is how that result changes with alignment,
match density and tail handling.

Use [Fast_Strings](../libs/fast_strings/README.md) to compare counting, byte
and substring search, and ASCII operations. Vary one choice at a time where
possible, including accumulator width, block size, early exits, conditional
stores, slice bounds and helper contracts. Check generated code to see
whether the compiler actually vectorized each loop.

Measure short and long inputs, sizes around block boundaries, different
alignments, sparse and dense matches, and repeated prefixes. Include slices
ending at `Positive'Last` in correctness tests. Publish the frontiers by
workload and identify which changes affect code generation, proof or both.

### 3. Build a collection of executable proof patterns

The [proof guide](PROOF_GUIDE.md) draws on [eleven patterns](../experiments/proof_patterns/README.md)
with two applications each and six vector API studies. The
[handbook outline](PROOF_PLAN.md) maps the studies to chapters. The
[investigation tracker](../experiments/proof_patterns/PLAN.md#investigation-tracker)
records which observations need more evidence.
Run `make -C experiments/proof_patterns replay` to compare the guided
and alternative proofs. The first comparison found
that the benefit of splitting a bit operation depended on the operation,
the GNATprove distribution and the step budget.

For each pattern, keep a small proved example, a controlled alternative,
the outcome at a stated budget, an explanation and a link to a real use.
Record which obligation remained open or that both versions proved.
Try the technique on a second problem before
recommending it generally. If a new release proves the difficult example,
investigate whether the advice can be retired.

| Pattern | Real use |
| --- | --- |
| Bound a modular subtotal by the number of elements processed | [Fast_Strings.Count](../libs/fast_strings/src/fast_strings.adb) |
| Relate slices with different lower bounds to the caller's indices | [Fast_Strings.May_Match](../libs/fast_strings/src/fast_strings.adb) |
| Preserve a quantified property across a local update | [Ore.Bit_Cursors.Put_Bits](../libs/ore/src/ore-bit_cursors.adb#L390) |
| Decompose a symbolic shift or mask into smaller proof steps | [Ore.Bits.Lemma_Extract_Value](../libs/ore/src/ore-bits.adb#L664) |
| Relate an incremental computation to a recursive prefix model | [BWT.FM_Index.Rank](../experiments/BWT/src/bwt-fm_index.adb) |

### 4. Automate exploration and release comparisons

The [first automated search](../experiments/proof_frontiers/SEARCH.md)
crosses seven Count block widths with every subset of two optional bounds.
Run `make -C experiments/proof_frontiers search` to generate release
comparisons, tables and plots. The [paired examples](../experiments/proof_frontiers/CASES.md)
extend the comparison to Levenshtein distance, the common prefix of two
suffixes and the decimal digit count used in formatting. Run
`make -C experiments/proof_frontiers cases` for those comparisons.

Once the runner checks proof coverage, automate annotation removal and
implementation searches under fixed budgets. Summarize new frontier points,
regressions, obsolete workarounds and unsuccessful approaches worth
remembering. Start with generated tables and plots.

Extend the study to [edit distance](../experiments/sequence_diff/README.md),
[suffix sorting](../libs/spark-sais/README.md) and
[floating-point conversion](../experiments/float_text/README.md). Where
implementations currently prove different properties, establish a common
guarantee before comparing them.

### Before Stage 5. Make release comparisons incremental

Bring the storage and replay work from Stage 7 forward. Use a [single
runner](../tools/research/README.md) for the existing experiments and
new studies. Keep a local history outside Git, including the raw proof
reports and the inputs needed to interpret them.

Adding a release should run only the missing proof trials. Match the
actual sources, project files, proof switches, toolchain, host and
repetition. Recheck coverage before accepting historical evidence. Keep
timeouts, tool failures and incomplete analyses out of the reusable set.
Remeasure native performance in one session across the compared releases.

The [first replay test](../tools/research/README.md#checking-reuse) added
FSF 16.2 to a run of FSF 16.1. It reused the two earlier proofs and ran
two new ones. Changing the budget reran all four. Use `--fresh` to audit
the history with a cold run.

### 5. Discover proof-sensitive source transformations

**Which equivalent Ada formulations make a proof easier without slowing
down the program?** Start by reproducing the [decimal digit count](../experiments/proof_frontiers/CASES.md#a-proof-sensitive-division).
At 5,000 Z3 steps, all five installations proved the loop invariant with
`Q / 10 / 10` and left preservation open with `Q / 100`. GCC produced
identical machine code for both versions on the test machine.

The [first arithmetic study](../experiments/proof_frontiers/ARITHMETIC.md)
compares division and multiplication in bases 2, 10 and 16 on unsigned
32-bit and 64-bit words. Only decimal division showed a difference in
proof success. Run `make -C tools/research OPTIONS="--only arithmetic"`
to repeat it with the current installations.

The [first-match study](../experiments/proof_frontiers/FORMS.md) tests
the six remaining transformations in one search loop, including sliding,
quantifiers and invariant coordinates. It measures full proof and flow
separately on all five installations. Run
`make -C tools/research time OPTIONS="--only forms --only patterns"`
to compare this small package with the multi-package proof patterns.
Repeat a promising rewrite on a second application before generalizing.

For each pair, state the preconditions for equivalence and check both
results and run-time safety, including intermediate overflow. Record
proof outcomes, proof cost, generated code and execution time under the
same budgets and workloads. Publish a replayable example and any
counterexample that limits the rule. Take promising rewrites to the
[Lean formalization](#a-connection-to-lean) for a general theorem.

### 6. Minimize proof guidance across the corpus

**How much guidance can we remove while preserving the original
guarantees?** Extend the [Count search](../experiments/proof_frontiers/SEARCH.md)
to all of [Fast_Strings](../libs/fast_strings/README.md), then
[Ore](../libs/ore/README.md) and [sequence_diff](../experiments/sequence_diff/README.md).

Generate variants in scratch directories. Remove assertions, loop
invariants and lemma calls individually and in groups. Freeze executable
code, public contracts, ghost models and trusted assumptions. Check proof
coverage independently, including nested helpers and generic instances.
Rerun the full tests and proofs on each proposed reduction.

Publish a table by project, release and budget showing the original and
smallest successful annotation sets found, wall time, CPU time and
repeatability. Remeasure the original and reduced versions with fresh
proofs to find reductions that make the remaining proof more expensive.
Replay each reduction across releases to distinguish guidance already
removable on FSF 15 from guidance that becomes removable on later
builds. Reserve claims of minimality for exhaustively searched sets.

The [first Stage 6 study](../experiments/proof_frontiers/GUIDANCE.md)
compares six implementations of Count, byte Find and May_Match. All five
releases proved the same seven of 56 invariant sets at the main budget.
The outer Count bound was removable even on FSF 15. Use the
[interactive plot](../experiments/proof_frontiers/guidance.html) to compare
frozen bodies with the smallest confirmed guidance per release, including
at a tighter budget. Replay with
`make -C tools/research REPS=3 OPTIONS="--only guidance --fresh"`.

The [scan study](../experiments/proof_frontiers/GUIDANCE.md#reverse_find-and-ascii_prefix)
extends the comparison to byte Reverse_Find and ASCII_Prefix. It tries
all invariant subsets and seven proof rewrites. One intermediate assertion
helped Reverse_Find at an exploratory limit on FSF 16.1 and 16.2. Recheck
that effect before recommending it as a pattern. Replay just the scans
with `make -C tools/research REPS=3 OPTIONS="--only scans --fresh"`.

The [text study](../experiments/proof_frontiers/GUIDANCE.md#is_utf8-and-substring-search)
includes Is_UTF8 and both directions of substring search. It keeps
previously studied helper invariants fixed and charges each caller for
proving its dependencies. Like Count, Is_UTF8 admits a shorter proof
on every installation. Replay this subset with
`make -C tools/research REPS=3 OPTIONS="--only utf8-search --fresh"`.

Next cover the remaining Fast_Strings operations, starting with the
in-place updates Replace, To_Lower_ASCII and To_Upper_ASCII. Test how
they establish the new prefix while preserving the untouched suffix.
Extend the search to assertions and lemma calls in Ore and sequence_diff.
Track human or agent time spent finding proofs separately from machine
time to replay them.

### 7. Track verification progress across releases

**How does the performance and proof frontier move as SPARK evolves?**
Build on the incremental runner introduced before Stage 5. Detect new
releases and periodically replay a versioned, frozen corpus against GNATprove
builds. Keep changes to the corpus and benchmark environment visible so
readers can tell which runs are comparable.

Generate a static dashboard with a short weekly summary of newly proved
cases, regressions, obsolete workarounds, frontier changes and new proof
patterns. Link each finding to the source pair, tool identities, budget,
measurements and replay command. Show timeouts, inconsistent repetitions
and unsupported configurations separately. Aim for a ten-minute weekly
review with enough evidence to reproduce any surprising result.

## A connection to Lean

Keep Ada semantics and rewrite theorems with the Lean formalization.
Use spark-world to supply concrete transformations and test their effect
on verification and performance.

A first candidate is replacing a read-only slice with a one-based string
of the same length. Suppose `S (41 .. 43)` contains `"abc"`. When we pass
it to a parameter `P` of subtype `String (1 .. 3)`, the slice slides so that
`P (2) = S (42)`. Searching for `'b'` returns 2 in the helper and 42 in
the original slice.

For a slice starting at `From`, a proposed rewrite for `Fast_Strings.Find`
maps a local result `I` back with `(if I = 0 then 0 else From + (I - 1))`.
The parentheses matter. If `From = Positive'Last` and `I = 1`, computing
`From + I` first can overflow. A theorem should cover absence, the first
matching index and the checks performed by both programs. State the
hypotheses and the limits of the Ada model alongside the result.

# Ordered matching for Regpat

[`try_from_first`](Scan.lean) and [`execution_first`](Search.lean) explain
the result of an ordered search. Imagine listing **every** success in
order of input start, then in order of alternatives, retaining duplicates
and all captures. Search returns the first result in this list, or the
no-match value when the list is empty.

From `libs/spark_patterns`, run `make prove-lean` with
`lean` on `PATH` or `LEAN` set to its executable. The shared driver needs
Python with Libadalang for the Regexp export. Set `LEAN_PYTHON` to select
the interpreter. The driver builds from source in a temporary directory,
treats warnings as errors and checks the axiom
dependencies of 59 ordered-search results. Tested with Lean 4.37.1.

## Main results

[Language.lean](Language.lean) gives token streams a grammar-level
interpretation `Source.Reads`. Concatenation binds a continuation to
**each** success, including its resulting registers. Alternatives are
ordered. An atom takes one step per copy. A group repeats the complete
body and saves a capture at each successful close. `Reads.bounded` proves
that a successful path never moves backwards or past the window.

[Machine.lean](Machine.lean) defines a separate interpreter on byte
offsets, with a cut at the first top-level bar, a stack budget, atom
progressions and capped group counts. [Refine.lean](Refine.lean)
proves the repetition equations for an arbitrary continuation. In
particular `capped_eq` justifies the cap after *each* successful copy,
even when the body can match the empty word.
[`Machine.compiled_search`](Correct.lean) proves that for a balanced
token stream encoded with its correct height, the interpreter gives
the first projected success over all starts and paths, or the specified
missing value. The result includes the complete capture environment.

[Frames.lean](Frames.lean) defunctionalizes the continuations. It proves
`frame_equation` for the one-step function `expand` on every machine
state. [Transfer.lean](Transfer.lean) then proves
`Machine.verified_search` for any well-founded implementation satisfying
the same step, entry, solver and outer-search equations. Its local
simulation premise is the central obligation in the mapping below.

## Manual correspondence to SPARK

Lean checks the theorems about the definitions here. The mapping to
Ada is by hand. Replay neither parses Ada nor adds assumptions to
GNATprove. In particular, machine arithmetic, array safety, lexical
analysis, the individual byte tests and memory management remain on
the SPARK side.

### Applying `verified_search`

1. Fix a legal source, flags and one input window. Take `xs` in scanner
   order, `h = P.Peak`, `bytes xs = P.Used`. Index labels by the sum
   of preceding token costs. Costs are positive, so labels need no
   identification across distinct occurrences. `Stored` follows from the
   decode and bar properties below. [Compiler.Script](../../src/spark_regpat-compiler.ads)
   defines the ghost tape directly from prefix lengths and byte fields.
   `Lemma_Script` equates any complete compilation with this tape
   up to the ignored capacity. This is how the Ada proof relates the
   public source and compiled interfaces.
2. Use `W.Lo,W.Hi` for `first,last`. Map `Lazy` to the priority and
   `Low,High` to the integer bounds, replacing `Unlimited` by `none`.
   The scanner and decoder exclude inverted bounds. The atom predicates,
   extended by false outside the window, give `accepts` and satisfy
   `fits` by [Atoms.Accepts](../../src/spark_regpat-atoms.ads).
   Registers are one-based pairs of zero-based, half-open offsets.
   A reversed pair is absent. The opening token gives the capture slot,
   zero for a noncapturing group. `save` writes the entry and exit
   offsets to that slot only when it exists.
3. For the implementation type `X`, take the states reachable by either
   edge from admissible starts. The readiness, range and progress
   contracts are inductive on these paths. Interpret a branch as
   `.segment .expression`, a chain as `.segment .chain`, each with
   the same PC and exclusive stop. The cursor holds the current offset
   and registers. Reverse the active frame prefix `1 .. Top` so the
   top is first, dropping all inactive slots.
4. A group represents `(opening, inside, closeAt, tail, stop)` with the
   two residual counts. `PC` is inside, immediately after the two-byte
   opening. The opening supplies the slot and the close supplies the
   priority. These fields are set on entry and unchanged by suspension
   and resumption. Pushing stores the decremented counts and entry
   offset. Popping writes the capture, exits a completed empty copy
   or caps the remaining count as in `returnPoint`. These are the
   [Open, Group and Finish rules](../../src/spark_regpat-rules.ads).
   The delimiter and nesting lemmas below supply the interval facts
   needed to exclude the defensive rejections on these paths.
5. A probe keeps the current endpoint in the cursor. Its list in
   `.probe` contains **only the subsequent endpoints**, advancing by
   `Step` towards `Goal`. An atomic transition to one endpoint enters
   the chain directly. Multiple endpoints enter the probe. Its first
   child takes the current endpoint, and its optional second child
   advances by one stride without changing the registers. Thus the
   [Atomic and Probe rules](../../src/spark_regpat-rules.ads) give
   `advance` and the probe equation via `try_endpoints_eq`.
6. [Paths.Updated](../../src/spark_regpat-paths.ads) applies the indicated
   stack edit and destination to the **parent** state for each edge.
   With these projections the four decision tags commute with `expand`.
   This is a manual case argument for the `rule` premise. The Ada
   [Lemma_Node](../../src/spark_regpat-semantics.ads) proves that any
   edges satisfying the case equations give the same solution.
   [Paths.Initial](../../src/spark_regpat-paths.ads) gives the entry
   state with no active frames and all registers absent.
   [Selection.Project](../../src/spark_regpat-selection.ads) uses the
   Ada index origin, subtracts one from exclusive ends, and maps
   missing or unrepresentable spans to `No_Match`.
7. Integer calculations in Lean use naturals after the Ada range proofs.
   Saturating subtraction models the explicit decrements capped at zero.
   Remaining differences such as `W.Hi - Pos` are nonnegative by the
   input invariants. The group budget and endpoints use wide arithmetic
   in SPARK. The maximum admissible start is `Natural'Last - Origin`.
   Thus its successor also fits. No unchecked integer wraparound is a
   premise of this mapping.

### Ordered decisions and search

- Fix the matcher, data and window. Use valid [`Paths.State`](../../src/spark_regpat-paths.ads)
  values for states. Map [`Rules.Expand`](../../src/spark_regpat-rules.adb)
  to `Node` in [Search.lean](Search.lean). Reject, Hit, Single and Fork
  correspond to failure, success, one child and two ordered children.
  Both children use the original offset, registers and frames. A failed
  first child cannot change the starting state of the second.
- The [`Order.Child`](../../src/spark_regpat-order.ads) contract gives a
  decreasing natural rank for each child, the well-foundedness premise
  of `execution_first`. [`Semantics.Solve`](../../src/spark_regpat-semantics.ads)
  supplies the `Node.select` equations. Interpret a successful verdict as
  `some` of the last offset and all saved spans, and Miss as `none`.
  [`Search.Execute`](../../src/spark_regpat-search.ads) specifies the same
  answer for the iterative implementation.
- [`Selection.Try_From`](../../src/spark_regpat-selection.ads) uses starts from
  `W.Lo` through `min(W.Hi, Natural'Last - Origin(Data))` inclusive.
  In [Scan.lean](Scan.lean), `try_from_first` takes the single-trial
  result at each admissible start and applies `Project` only on success.
  The theorem permits an empty start interval. `answer_first` also
  allows a jump across provably failing starts. `first_byte` requires
  that every success pass the byte test, which an empty match can violate.

### Groups and bytecode boundaries

- In [Grammar.lean](Grammar.lean), project [`Regpat_Syntax.Scan`](../../src/regpat_syntax.adb)
  to Open, Close, Bar and ordinary tokens with positive `Cost`. A class,
  an escape or a literal contributes one ordinary token. A group
  multiplier is part of Close. For streams passing the other lexical
  and encoding checks, `Segments.scan_grammar` equates completion at
  depth zero with the structural grammar and gives its exact peak.
- [Segments.lean](Segments.lean) proves the first outer bar and
  matching close split the grammar, including empty alternatives.
  [Offsets.lean](Offsets.lean) assumes the decode guarantee of
  [`Compiler.Lemma_Token`](../../src/spark_regpat-compiler.ads) at each
  prefix sum of costs. `Encoded.slice` transfers it to subintervals.
  `Encoded.delimiter_eq` connects [`Segments.Find`](../../src/spark_regpat-segments.ads)
  to the structural walk. `alternative_cut` uses the scanner facts that
  a bar sets `Alternation` and occupies one byte. `group_cut` starts
  just after Open and gives both the Close address and the tail address.
- [Storage.lean](Storage.lean) forgets captures, counts and priorities.
  Project control transfers to `Move`, ignoring steps that leave the
  structural interval and stack unchanged. A Group point denotes the
  whole group plus its tail, retaining the opening token conceptually
  even though its PC points inside. Enter pushes, Finish pops before
  retrying the group or taking its tail. Both sides of a fork start
  with the same frames. For every such path, `peak_suffices` bounds
  active frames plus remaining nesting by the scanner peak. `can_enter`
  shows that the defensive full-stack rejection cannot occur on these
  paths. This bounds each state's frame array. The list of pending
  alternatives in [Search](../../src/spark_regpat-search.adb) can grow
  independently.
- `Tree.bind` places the continuation at **every** child success.
  `group_first` permits an inner retry after a failed suffix, as in
  `^(a|aa)b$` on `aab`. [Groups.lean](Groups.lean) includes the closing
  capture in each body result. `repeatGroup` uses `Enter_Or_Exit`,
  `Suspended` and `Finish` to order repetitions. After an empty success,
  exit once no required copies remain. Assuming each result moves
  monotonically within the input window, `group_budget` proves that
  increasing `W.Hi - Pos + Low + 1` cannot change the ordered tree.

### Repeated atoms

- [Repetition.lean](Repetition.lean) takes mandatory steps first.
  [Priorities.lean](Priorities.lean) orders the optional choices. Greedy
  tries another step first. Lazy tries exit first. `atomic_priority`
  identifies a legal count from the original entry and proves every
  higher-priority legal count failed. `same_failure` preserves match
  existence under either priority, with arbitrary suffix and captures.
- In [Atoms.lean](Atoms.lean), `primitive` implements the interface of
  [`Atoms.Width` and `Accepts`](../../src/spark_regpat-atoms.ads). The
  fixed capture registers determine a backreference's width. Success
  advances by this width and preserves the registers. Extend the test
  by false outside the window. `Accepts` supplies the upper bound on
  the resulting offset. `Greedy_Count` supplies `GreedyCount`, which
  `greedy_count_exact` identifies with the count of individual steps.
- A nonempty progression at positive stride `d` runs between
  `base + Low*d` and `base + count*d`. `try_endpoints_eq` connects
  `Rules.Try_Endpoint` with that list for an in-window goal.
  `choices_first` proves the resulting search agrees with individual
  steps, even if the suffix fails. For width zero the list contains
  only `base` if `Low = 0` or the assertion passes. Otherwise it is
  empty. This shortcut requires unchanged captures.
- [`unlimited_first`](Stride.lean) proves that the unbounded
  positive-width limit `W.Hi - base` gives the same answer as any
  larger finite limit. For an unbounded zero-width assertion, use
  any limit at least `Low` in the one-step semantics.

[Audit.lean](Audit.lean) checks both reported lazy-repetition cases,
greedy and lazy captures, a group requiring an inner retry, nullable
groups, assertions, a multi-byte stride and nested bytecode boundaries.

## Checking the correspondence on actual executions

`make test-bridge` builds and audits both proofs, then feeds the output of
[a test-only Ada child](../../tests/spark_regpat-model_traces.adb) into
[Replay.lean](../Replay.lean). The Ada driver checks that each scanned
token decodes as expected, including class membership for all 256 bytes.
It sends non-reference atom widths and passing offsets. For references
Lean evaluates equality of the folded slices in the current registers.
Replay checks the peak, encoded size, projected public result and every
state and decision of the complete unpruned tree for each admissible start.
This includes both children of forks even after a successful first child.
It is a regression test for the manual mapping. No test result enters
a theorem as an axiom.

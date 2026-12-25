# Correctness proof

For every successful call to `Compile (Pattern, P, Status)`, the proved
result for **any** subsequent `Text` is

```ada
Search (P, Text)     = Pattern_Accepts (Pattern, Text, False)
Full_Match (P, Text) = Pattern_Accepts (Pattern, Text, True)
```

`Search_With` and `Full_Match_With` return the same answers with reusable
storage. The right-hand side is a byte grammar and a denotation over
spans. It has no parser stack, syntax tree, instructions or worklists.
`Compile` establishes `Compiled_From`. A caller instantiates the result
above with `Lemma_Compiled_Match`. The [client proof](../tests/verify_client.adb)
checks the entire call sequence through the public API.

The result is Boolean. The language of a lazy quantifier is the same
as that of the corresponding greedy one. No contract selects a preferred
span, orders captures or implements another regex dialect.

## Unit structure

| Unit | Contents | Proves |
| --- | --- | --- |
| `Spark_Re_Common` | limits, `Compile_Status`, `Byte_Set` | shared definitions |
| `Spark_Re_Trees` | tree types, `Tree_Valid`, `Matches`, `Nullable`, `Reduced` | span semantics, empty spans and nested repetition |
| `Spark_Re_Trees.Parsing` | scanners, lexical models, `Grammar`, `Pattern_Valid`, `Pattern_Matches`, `Parse` | lexical refinement, parser soundness and completeness, derivation-independent matching |
| `Spark_Re_Trees.Coalescing` | adjacent runs over one alphabet | sum of counts and equivalence on every span |
| `Spark_Re_Trees.Counted` | simplification and length guard | per-span length rules and equivalence in both modes |
| `Spark_Re_Trees.Matching` | instructions, `Compile_Tree`, simulator, path model | tree-to-NFA equivalence and the simulator model |
| `Spark_Re` | public API, storage selection | capacity, compiler certificate and end-to-end result |

The two large layers share only the tree. `Spark_Re_Trees.Parsing` never names
a program, an instruction or an NFA state. `Spark_Re_Trees.Matching` never names a
pattern span, a scanner or a grammar level. Neither withs the other. The
parser-completeness proof lives entirely inside the parsing unit and uses no
compiler or simulator theorem.

The following predicates are declared in a spec and defined in its body,
so clients can use their contracts without unfolding their definitions.

- `Grammar` is the parser's derivation relation. `Parse` produces it and the
  facade passes it on. Only the parser body sees what it means.
- `Pattern_Valid` is byte-only syntax acceptance. Grammar derivations imply
  it, and `Parse` cannot report a syntax error when it holds.
- `Pattern_Matches` gives byte-only span semantics; clients use the grammar
  refinement lemmas without unfolding its lexical walk.
- `Tree_Compiled` is the matcher's construction certificate, packaging the
  accepting state and root `Compiled_Shape` that `Compile_Tree` establishes and
  `Lemma_Compiler_Correct` consumes. The facade joins a parse result to a
  compile result without seeing the instruction layout.

## Storage and compilation status

The same pure parse operation supplies the tree for compilation, sizing
and the ghost certificate. A limited result with a constrained subtype
is built in place. The facade chooses a tree buffer of 16, 32, 64, 128, 256 or
`Max_Nodes` entries, each capped at the instance limit. The bound
`Node_Budget` allows two nodes per pattern byte and two for the last
alternative. `Get` describes an unused node outside the physical buffer
as `Blank`. Every write is proved to fit the physical buffer. A node
failure implies a pattern length of at least `Max_Nodes / 2`. In
particular, selecting a smaller buffer cannot cause a premature
`Node_Limit`. The parser also bounds the frame stack by the available
opening parentheses and the root frame.

The parser keeps bracket sets in a separate table. A literal needs no
entry and a wildcard uses class slot zero. For a partial buffer,
`Mask_Space` reserves `Capacity / 6` entries. The node budget ensures
that twice the input length fits in `Capacity`. A bracket class occupies
at least three bytes, so its end offset divided by three is positive,
fits the table and strictly exceeds every earlier class slot. In a
full buffer the source may be much longer. In that case the parser
uses the new node id as the slot and reserves `Max_Nodes` entries.
For example even a single node can store `[ac]`.

`Slots_Fit` bounds earlier slots by the prefix already parsed.
`Same_Node` compares both node fields and the bytes accepted. The proof
of `Add` uses freshness to preserve this relation for every older node
even when it changes the table. `Same_Classes` carries equality of the
whole table through the two tree simplifications. The mask table in the
compiled program has its own capacity and encoding.

For a valid pattern within the byte limit, `Node_Limit` is equivalent
to `Parser_Requirement (Pattern) > Max_Nodes`. The ghost function
`Remaining` counts leaves, including empty alternatives, and postfix
quantifiers directly from pattern bytes. It also computes the maximum
group depth. A tree with `L` leaves and `Q` unary nodes has `L - 1`
binary nodes, so it requires `2 * L + Q - 1` slots. The frame stack
requires one plus the peak depth.

During parsing there can be multiple roots. The number of allocated
nodes plus the number of roots is `2 * L + Q` for the prefix read so
far. Joining two trees consumes one root while allocating one node.
`Frame_Span.Below` counts the roots in the suspended parent frames.
`Same_Requirement` combines this prefix count with the independent
suffix demand. It accounts for both stack overflow and node allocation
failure. Closing the last term leaves precisely one root on success.
`Leaves_Fit` shows that twice the number of byte tests is at most
this sum of nodes and roots. The parser checks its invariants after
the last successful token, before flushing the final term. That flush
must also preserve the bound. `Lemma_Byte_Nodes` transfers the count
through appends and simplification. The number of stored masks is
at most the number of byte tests, so the default program can reserve
`ceil (Max_Nodes / 2)` masks without limiting the language.

The byte-only `Pattern_Valid` implies that `Compile` cannot return
`Syntax_Error`. Conversely, success proves validity. `Pattern_Too_Long`
is equivalent to exceeding `Max_Pattern_Length`. Resource limits can
prevent a complete syntax check.

`Compilable` requires a successful parse, enough instruction slots
including acceptance, and at most 65,536 visits during expansion.
`Compile` succeeds **if and only if** this predicate holds and both
program capacities are at least those returned by `Capacity_For`.
The nested builder and `Compile` preserve both discriminants even on
failure. This is explicit in the contract because a variable declared
as `P : Regex.Program;` can change discriminants on whole-object
assignment. `Verify_Client` proves that compiling into a fresh default
object succeeds exactly when compiling into a sized object succeeds.
The state count on success is exactly the predicted size. A failed
parse has a sizing result of one state and zero masks. The compiler
invalidates the output on every failure. The proof relies on no
previous contents of that object.

## Proved simulator specification

`Search (P, T) = NFA_Accepts (P, T, False)` and
`Full_Match (P, T) = NFA_Accepts (P, T, True)` are public ghost postconditions.
Invalid programs reject input in both the implementation and the model.
The facade conjoins the compiled length guard with the matching layer's
predicate. The guard's equivalence to the original tree is proved below.

The model in `src/spark_re_trees-matching.adb` uses the following definitions.

- `Epsilon_Edge` permits split edges and anchors whose condition holds at the
  current text boundary. Sentinel zero is never an epsilon destination.
- `Epsilon_Reach (..., Target, Steps)` means that a live target is a seed or
  has an epsilon predecessor reachable with one fewer step. Thus it describes
  paths of at most `Steps` edges, including zero-edge seed paths.
- `Model_Closure` selects exactly the states with such paths bounded by the
  compiled state count. `Lemma_Closed_Reach` proves that every closed superset
  of the seeds contains these states. The implementation proves that its
  result is closed and agrees with `Model_Closure`, establishing the least
  closed superset, including for cyclic and nullable NFAs.
- `Model_Step` selects a destination iff some active consuming instruction
  accepts the current byte and points there. Search also seeds the entry
  state at each new boundary.
- `Model_States` defines the active set recursively by text offset: initial
  closure, then a byte step and another closure. Start/end anchors use the
  absolute input boundaries. `NFA_Accepts` tests acceptance at the final
  boundary for whole matching, or at any boundary for search.

These definitions do not call `Advance`, `Closure`, `Sparse_Closure`, `Run`, or `Run_With`.

## Why the worklist is complete

The executable `Sparse_Closure` uses the reached set's dense list as an
append-only queue. `Length` counts discovered states and `Done` counts processed
entries. For a nonzero identifier, `Contains` checks that its inverse
index points into the live prefix and that the dense entry at that
position holds the identifier. This last test rejects stale indices even
when a later insertion reuses their old slot. Sentinel zero has a
separate bit and never enters the dense list.

`Sparse_Valid` proves that every dense entry has its exact inverse and
that `Length` equals the cardinality of the live part of the Boolean
`View`. A missing live state therefore implies room to append it.
`Include` preserves the correspondence and every existing dense entry.
`Clear` resets length and the sentinel bit. No element in either array
has to be rewritten to empty the set.

`Advance` uses the same storage for the old queue and its successors.
After reading entry `I`, it can add at most one target. The invariant
`Length <= I` and the frame condition on `Include` preserve all unread
entries. A ghost snapshot of the old queue gives the transition image
against which the new prefix is checked. The old inverse index is no
longer needed once the scan starts. `Seed_Step` adds the entry in search
mode and establishes equality with `Model_Step` for both the cache and
the sparse loop. `Lemma_Step_Equal` transports that result from the
actual view to the mathematical state set. `Sparse_Closure` continues
from the new prefix and clears the sentinel bit before following
epsilon edges.

A nonzero workspace has one set satisfying `Sparse_Valid` and capacity
equal to the compiled state count. `Direct_Only` recognizes descending
paths ending at acceptance or a repeat block with a fixed end position.
`Simple_Split` permits branches to lower-numbered instructions with
disjoint sets of initial bytes, including literals and classes.
At most one branch can consume the next byte. For these programs the
direct matcher cannot exhaust its budget or need simulation.
`Workspace_Size` can then return zero, and the zero-capacity variant
has no arrays. Supplying the full state count always works. A block at
the program entry can also need no workspace when search restarts directly at its exit.
Here a whole match uses the block and a search takes the descending
path below it. The direct scan stays at or below the selected entry.

`Initialize` establishes `Matcher_Valid` and both reusable calls preserve
it, including on early returns. No state from an earlier call is visible
when simulation starts. Another program can reuse the workspace if
its capacity satisfies the same precondition.

The ghost `Closure` adapter takes arbitrary Boolean seeds and constructs
a sparse set for their live prefix. `Lemma_Reach_Live_Equal` proves that
the zero sentinel and unused capacity do not affect reachability.
`Sparse_Closure` establishes both closure and exact path reachability,
so its result proves the same theorem for these arbitrary seed sets.
The independent path relation does not mention either implementation.

`Processed_Closed` says every permitted edge from a processed state reaches
an already discovered state. Each iteration processes the next queue entry.
The queue either empties early,
or `Done` reaches the state count while `Length` cannot exceed it. In both cases
`Done = Length`, so every discovered state has been processed and the final set
is epsilon-closed. During this scan, `Seen` records whether a processed
entry was accepting. `Summarize` uses the inverse index of each reached
state to relate it to an entry among those already processed. This
establishes `Seen = Accepting (Self, View (Result))` and saves a second
pass over the same entries.

For soundness, each newly discovered state receives a ghost path depth and
satisfies `Epsilon_Reach` at that depth. Depth is bounded by the iteration
number. `Lemma_Reach_Monotone` raises this bound to the state count at exit.
Completeness follows from `Lemma_Closed_Reach`. Array extensionality is proved
separately so equal state sets can be substituted in the recursive model.

`Lemma_Next_States` relates the closure of the new seeds to the next
boundary in the model. `Lemma_Stop` uses the absence of earlier
search hits to justify returning the current hit at the final
boundary. It also justifies returning on any earlier search hit.

`Run_With` maintains equality between its current state set and `Model_States` at
the current offset. For search it also records that no earlier boundary was
accepting. These invariants cover early success and exhaustion of the input.
A static extensionality lemma transports the byte-transition image between
equal state sets before restart insertion. Its proof uses plain state
arrays and needs no unfolding of the recursive text model.

## Caching interior transitions

For a program of at most 64 states on an input of at least 96 bytes,
`Accelerate` builds a small DFA on demand. The initial closure has
already run. `Run_With` handles the transition into the final boundary.
In between, both anchor conditions are false. The program and match
mode are fixed for the call.

- `Save` and `Restore` preserve the state set exactly between the sparse
  representation and a 64-bit bitmap. Every saved closure excludes the
  sentinel zero.
- `Transition` means the byte step with the appropriate restart,
  followed by an interior closure. `Interior_Step` implements it.
  `Lemma_Same_Targets` lifts pointwise equality of consuming edges
  to equality of `Model_Step`. The same source witnesses membership
  of each target and the restart condition is unchanged.
  `Lemma_Step_Equal` uses this for two views of one active set.
  `Lemma_Transition_Equal` extends the equality through closure.
- `Classify` assigns a label to a byte on its first use. Each label has
  a permanent representative. `Valid_Symbols` requires that every
  consuming instruction accepts both the byte and its representative
  or rejects both. `Lemma_Interchangeable` applies `Lemma_Same_Targets`
  to two bytes and the same active set, then transfers the result
  through closure. `Lemma_Extend_Index` shows
  that the additional label cannot invalidate earlier transitions.
  Every saved edge uses a representative that stays unchanged.
- `Remember` looks up a complete bitmap or stores it at a fresh vertex.
  A vertex number keeps its meaning as the table grows. `Valid_Cache`
  requires every nonzero entry to describe a `Valid_Move` from one
  stored set to another on the label's representative. In search mode
  an accepting vertex can have no outgoing moves. A zero entry or an
  unclassified byte leaves the next step to the caller.
  The proof checks that a new vertex leaves every older edge valid,
  then checks the modified row and finally the whole table.
- `Cached_Run` advances using only the vertex number and the two
  lookups from byte to label and from (label, vertex) to vertex. Its
  invariant equates the stored bitmap to `Model_States` at the current
  offset and rules out earlier search hits. In `Accelerate` the
  bitmap and the sparse set each represent `Model_States` for the
  same prefix. If the offset did not change, the old sparse set and
  acceptance flag still hold. Otherwise the matcher restores the new
  bitmap. `Restore` reconstructs the sparse set and the acceptance flag
  in one pass. The invariant after bit `I` states membership for every
  index and the existence of an accepting bit among indices 1 through
  `I`. A new label can allow a hit at the same offset. Either the offset
  advances or the current byte goes from unclassified to classified.

The table stores at most 15 state sets and 15 byte classes. In the
matrix of four-bit destinations, a zero means a miss. A byte without a
label can use row zero to obtain this result. The separate array of
bitmaps is indexed by `Live_Vertex`, from 1 through 15. Every nonzero
transition has both endpoints in the allocated prefix of that array.
Even a run of zero hits starts and ends at a live vertex. The sparse
loop resumes at the current position if the last free vertex is used,
a sixteenth class is needed or 32 misses occur. The tables occupy
fixed stack space local to one call.

For a loop over several instructions with a fixed start, `Cache_First`
can send the match to the cache before any direct attempt. If it stops
before halfway with no hit and some live paths, `Run_With` gives the
direct matcher one attempt at offset zero. An accepting path suffices.
A definitive rejection rules out the only possible start. On `Simulate`
the same sparse set and offset are still available to continue the
proof. The condition is the same one that bypassed the direct attempt,
so this cannot repeat an earlier guess.

## Skipping impossible starts

`Exhausted` recognizes an empty set in whole-input mode, or a search
whose only remaining state is the initial start assertion. After the
current boundary has been checked, neither case can consume another
byte. `Lemma_Exhausted` proves by induction that even a restart at the
final boundary cannot accept. A start assertion is disabled there.

`Run_With` builds `First_Bytes` from the initial closure only for a
search whose entry instruction is not a start assertion and which
reaches the simulator. It covers all consuming byte sets in that
closure. Interior starts have both anchor conditions false, so their
closures are subsets of the initial closure. An accepting initial closure
already caused an early return. Whenever the entry is the only seed,
the next position needs only a restart. This includes a surviving
transition back to the entry itself. `Lemma_Skip_One`
proves that this restart cannot accept or consume a byte outside the
filter. The loop preserves equality with the model and rejection of all
earlier boundaries. The final boundary still enables end anchors.

## Direct matching

`Try_Direct` has three outcomes. Its postcondition proves that either
Boolean decision agrees with `NFA_Accepts`. On `Simulate`, both public
interfaces run the complete sparse simulator on the **original input**.
`Run_Sparse` creates the local set for a one-shot call only in this case.

- `Witness` uses `Lemma_Accepts_Path` to choose one accepting path if one
  exists. For a search, `Entry_For` can take the exit from a leading
  split if that exit is a mandatory byte test or another split.
  `Mandatory_Entry` checks that no higher-numbered instruction can
  accept or jump below it. An accepting path decomposes there. Its
  suffix starts at a legal search boundary and the split reaches
  the test without consuming input. Whole matches,
  the simulator and proofs about mandatory instructions in the full
  program still use the original entry.
- `Latest_Start` chooses the last search start from which that same
  accepting state and end position are reachable within the path
  budget. This choice is internal to the proof. A split reached after
  consuming input can return to the search entry, as in `a+?bc`.
  `Lemma_No_Return` shows that the chosen path cannot use that edge.
  The remaining path would fit within the original budget by
  `Lemma_Path_Monotone` and give a later start. The direct search can
  try just the other branch. It keeps both possibilities for a split
  reached without progress or in a whole match.
- `Plan_For` chooses a scan when compiling a program. `Internal_Valid`
  requires the stored choice to agree with the instructions.
  `Lemma_Plan_Stable` shows that recording the choice and marking
  the program valid leaves the choice unchanged. One case
  uses the latest start to filter a loop such as `(a|x)+?y`. If both
  branches rejoin at a split after consuming one byte, and the split
  goes back to the entry or to the key, the key must match at the
  very next offset. `Lemma_Joined_Byte` gets the path to that split.
  `Lemma_Loop_Key` rules out the back edge using `Lemma_No_Return`.
  The scan can find the next key and try the preceding position.
  A single test with the same loop structure works too. This rule
  applies only to search. A whole match of `x+y` on `xxy` must use
  the back edge.
- For an anchored loop over a literal, `Has_Initial_Run` tests at
  compile time whether the loop exit can begin on that same literal.
  Only a negative answer enables `Begins`. On any accepting path the
  exit cannot be taken during the run. At the first different byte
  the loop test fails and the exit must work. `Lemma_Initial_Run`
  proves this for entry at either the split or the first mandatory
  byte. Both checks use `Can_Start_With` at depth four with early
  acceptance allowed, which is necessary for either match mode.
  The compiler also stores the repeated byte and a mask of possible
  first bytes at the exit. `Exit_Filter` sets the bit for a literal,
  combines branches by union and uses all bits in every other case.
  `Lemma_Exit_Filter` proves that the mask admits every byte that
  could pass `Can_Start_With`. Collisions still require that probe.
  The filter inspects at most 32 bytes. If the run continues or the
  test is inconclusive the ordinary matcher retains the original input.
  For `^x*?xy` on `xy` the exit accepts `x`, so the filter must stay off.
- A rejected candidate cannot be the chosen witness's start. A leading
  start anchor forces the start to zero. A leading end anchor forces it
  to the final boundary. An initial accepting state accepts immediately
  in search mode. At other starts `Try_Starts` can use `Find_Byte`
  for a mandatory initial literal or interval, or two alternatives
  of those kinds. `Lemma_Pair` proves agreement between the interval
  test and the two operands. `Lemma_Second` identifies a mandatory
  second literal. `Lemma_Alternatives` covers both arrangements of
  two literal pairs. A split can precede both tests as in `ab|cd`
  or follow their common first byte as in `a(b|c)`. `Has_Byte`
  compares two 16-byte slices one position apart for consecutive
  tests. For a single byte it tests one slice against both intervals.
  Both cases are proved equivalent to
  an existential over those 16 possible starts. A final overlapping chunk
  can reject the tail.
  Offsets allow the last input index to be `Integer'Last`. For a class
  followed by a literal the scan locates the second byte and checks
  the first at the resulting start. Otherwise `Find_Class` moves
  the class lookup out of the scan and proves that no skipped byte
  belongs to the class. At a `Byte_Choice` involving classes, the scan
  uses their union. `Lemma_Choice` proves that an accepting path must
  take a first step through one of the two tests. This also covers
  overlapping classes, where simulation may still be needed.
- For deeper choices, `Filter_For` looks through at most four splits
  along any path. Two 64-bit sets record possible first bytes `A`
  and pairs `A B`, using `A mod 64` and `(5 * A + B) mod 64`.
  Independent sets for each position would always admit `in` for
  `if|end|begin`. The pair filter can reject it. When an alternative
  has just one known literal, the second set permits everything,
  including an absent second byte. Unknown starts disable filtering.
  `Lemma_Filter` proves that every accepting path passes the filter,
  even with collisions. `Find_Possible` proves every position it
  skips fails this filter. It chooses a one-byte or two-byte scan
  once per call. In the latter case a single remaining byte must
  fail the filter. If no filter is available, a successful
  probe at the final boundary proves existence. A failed probe still
  requires the full simulator.
- `Try_At` maintains forward reachability of the current instruction at
  the current offset. This proves any successful return. For completeness,
  if the candidate is the chosen start, the loop preserves a remaining
  path to the witness's accepting state. `Lemma_Split` unfolds the first
  transition of this path, including after a forced run. The stop is
  an accepting instruction, so the split is a different state and
  at least one step remains. `Path_After_Step` spends one unit on
  either outgoing edge. Keeping this arithmetic inside a ghost
  function also avoids finalizers for big integer temporaries in
  the executable loop on GNAT FSF 16. `Lemma_Can_Enter` rules out
  impossible split edges by inspecting their first step. At a non-final
  boundary `Can_Start_With` can follow three additional splits, treating
  every deeper choice as possible. `Lemma_Start_Byte` proves this test
  necessary for a path. When both branches remain possible,
  `Lemma_Can_Follow` applies the entry test after a possible consume.
  For a list of alternatives, `Can_Choose` walks left through at most
  eight splits. Each right alternative needs a possible first step and
  continuation. `Lemma_Can_Choose` uses the same decreasing depth and
  proves the test necessary even for cyclic graphs. At the depth limit
  the test can leave alternatives unresolved. A mismatch on a literal
  right branch can bypass the walk entirely.
  If both remain viable, the matcher may try one. It prefers a viable
  exit from a byte loop. From then on, failure returns `Simulate` and
  only the forward proof is required. Exhausting the step
  budget also returns `Simulate`. If the input offset stays fixed,
  the loop must decrease the remaining budget.
- `Forced_End` skips a run at a split that loops through one byte
  test. For a literal an impossible exit remains impossible at each
  intermediate occurrence of the same byte. For a wildcard with a
  consuming exit, `Next_Byte` searches for the first byte that could
  take that exit. If the exit splits between two literals, `Next_Either`
  finds the first occurrence of either one. In both cases no earlier
  byte could have ended the run. For
  other classes, `Disjoint` checks that every member rules out the
  exit, looking through at most one split. `Lemma_Run` advances both
  the reachable state and the required witness over the entire run.
  Its bound on the remaining path length lets `Lemma_No_Return` use
  the original witness even after advancing within a suffix.
  A search with multiple possible starts uses this shortcut only
  within the last `Probe_Length` bytes, bounding the rescanning of
  overlapping suffixes independently of the input length.
- `Find_Key` looks for a mandatory byte test beyond a split. It
  prefers a literal and can also choose a class before a branch.
  `Mandatory_Test` verifies that no edge above the selected instruction
  can pass below it, and that there is no earlier acceptance on those
  paths. `Key_Offset` decomposes a witness at that instruction.
  `Lemma_Literal_Prefix` extends this to at most seven subsequent
  literal instructions. `Has_Key` checks the byte or pair at the
  current position before calling `Find_Byte` to scan ahead. Either
  way, an accepting path's required offset cannot be skipped. For a
  split immediately after the test, `Lemma_Can_Enter` requires a
  viable successor. `Has_Key` may
  therefore reject a record lacking the required substring. The
  lookahead bound also limits recursion on programs with cycles.
- `Required_Final` checks that no live edge above a final byte test can
  bypass it. `Lemma_Final` uses path decomposition to place that byte at
  the last input position for a whole match, and for search when followed
  by an end assertion. Optional or alternative endings get no such
  shortcut unless the check succeeds.
- `Valid_Block` recognizes a byte run or a loop over a sequence of
  byte tests, followed by a fixed-width suffix ending in acceptance
  or an end assertion. A fixed end determines the only possible
  repeat count. `Fits` checks the remaining count, repeated bytes
  and suffix. `Lemma_Path_Fits` and `Lemma_Fits_Path` prove both
  implications between this predicate and a stopping path.
  `Match_Block` implements it, and `Lemma_Block_Result` connects it
  to the simulator theorem.
  If the suffix uses all the remaining bytes, there is no input
  to scan. `Lemma_Empty_Word` establishes the empty interval at
  the split in both `Match_Block` and `Lemma_Path_Fits`.
- In a word loop, `Phase` takes the remaining length modulo the
  word size. It is zero relative to the head at a split. Between
  splits, the remaining length determines which byte test applies.
  `Lemma_Remainder_Step` proves the arithmetic for a wrap at a
  multiple of the width. `Lemma_Phase` shifts that equality by the
  head instruction's index. `Lemma_Word_Step` relates the successive
  phases to NFA instructions.
  `Match_Word` can stop after one copy if the input slices one word
  apart are equal. `Lemma_Same_Bytes` transfers the tests by induction.
  Otherwise the loop continues with the actual input bytes.
- `Find_One` returns the first occurrence of a byte before an
  exclusive limit, or the limit itself. It skips a 16-byte block
  only if all comparisons fail and finishes with individual tests.
  `Counted.Boundary` uses the result to bound a prefix before a
  delimiter. `Class_End` needs it for a complemented literal, and
  `Next_Byte` uses it for a literal exit from a wildcard loop.
- `Run_End` verifies whole 32-byte blocks and locates the exact
  first mismatch in a literal run. `All_Equal` uses the same result.
  `Match_Atom` passes absolute indices to `Match_Mask` for a packed
  mask. For runs of at least 1,024 bytes it checks
  the first 32 bytes before `All_Members` expands the mask to a local
  table. An unrestricted interval accepts the whole slice.

The private program invariant validates the cached tests and repeat block.
A missing summary disables only its shortcut. An unanchored attempt starts
with a budget equal to the compiled state count, including consuming steps.
The first candidate and starts at least four bytes after the previous
attempt get a minimum of 64 steps. This lets a small loop finish a word
while limiting rescans at overlapping starts. A guess caps the remaining
budget at the state count. Only a start fixed at zero can use a fixed-end
block. Before the first guess, a fixed start allows a reset on consumption.
With a movable start only a forced run in the last 64 bytes can reset
the budget. A fallback is made at most once per input.

For a bound on the direct attempts, let `s` be the number of states,
`r` the remaining steps, and `e` the number of bytes still eligible
to reset the budget. At a fixed start `e` is the remaining length.
For a movable start it is the smaller of that length and 64. Each
ordinary step spends one unit of `r + (s + 1) * e`. A reset requires
`r > 0`, consumes at least one eligible byte and sets `r` to at most
`s`. The decrease pays for that step and each byte of the forced run.
Allow one extra step to exit. This gives linear work in the state count
per movable start. A terminal block scan can inspect the whole suffix
but occurs only at a fixed start. This accounting is separate from
GNATprove's proof of termination.

## Compiler facts established

`Slots` counts instructions recursively without expanding repetitions.
Sizing and emission use the same view of each node, `Reduced`, whose
span equivalence is proved below. For a finite repetition each mandatory
copy costs its child's size, and the optional suffix costs
`(High - Low) * (child size + 1)`. For an unbounded repetition,
`Prefix_Copies` counts `max (0, Low - 1)` mandatory copies before the
loop. The loop itself costs one child and one split. Its first visit
counts towards the minimum if positive. Saturation at `Max_States`
accounts for the extra accepting state.

`Repeat_Slots` uses the two counts and the unbounded flag from
`Effective_Bounds`. `Lemma_Repeat_Size` connects the compact view and
the full `Reduced` node. `Kind_Of` and direct child links let recursive
calls inspect the tree without copying a 256-bit class mask into each
stack frame. The length pass also packs its prefix and width summaries
and keeps the mask calculations outside the recursion.

`Class_Count` agrees with the recursive `Masks_Through` count.
`Prepare_Operands` establishes `Correct_Operands` before any emission.
`Byte_Operand` chooses between literals, complements of literals,
intervals and packed masks. The class scanner supplies two raw bytes
as possible endpoints. The compiler verifies any proposed test against
the full byte set, including for escaped or negated classes. A pair of
endpoints whose encoding would collide with a reserved operand uses
a mask. Repeated copies of an atom share its operand. `Earlier` looks
back through up to four tests needing masks, skipping other nodes. A hit reuses a proved equal mask. Only the next four such
tests can revisit any given node, keeping the whole pass linear.

A split uses the operand field for its second target. `Decode` interprets
a compact instruction as an opcode, byte set and two state numbers.
`Matches_Byte` agrees with the decoded membership test. The ghost `Image`
extends the caller-sized code array with dead instructions up to the
instance limit. The structural and stopping-path proofs use this image.
`Generate` receives a read-only class table and updates only the code and
its bounds. `Size_Correct` tracks the exact increment on success and the
shortage on state exhaustion. `Expansions_Needed` counts visits to
syntax nodes, including repeated empty subtrees that consume no slots.
The count saturates one past the limit. `Repeat_Work` accounts for
the visits in each copy. `Optional_Slots` charges one extra split for
each optional copy. `Prefix_Slots` adds the required copies to this
tail. Both functions also compute program sizes at runtime.
`Optional_Work` is a ghost function counting visits in optional copies.
All three check intermediate arithmetic using the limits on repetitions
and child sizes. `Work_Correct` proves that the visit counter
advances by the modeled amount on success and that an expansion
failure requires more visits than the remaining budget.

`Compile` retains its validity/status and well-formedness guarantees.
`Emit` additionally proves that a nonzero result names a fresh instruction,
that successful emission stores exactly the requested opcode, byte set and
successors, and that all previous instructions are unchanged. `Build` proves
that it preserves every instruction present on entry, including on failure.
In particular, patching an unbounded repetition's split cannot modify a
previously compiled continuation. The ghost function `Preserved`
compares the encoded cells up to the old count. `Emit`, `Build` and
both repetition loops use that same prefix condition. Since the class table
is fixed throughout emission, the postcondition of `Image` gives
pointwise equality of the decoded instructions on this prefix.

Successful `Build` also establishes `Fragment_Closed`: every newly emitted
instruction is consuming, splitting, or an anchor; each of its active edges
stays in the newly allocated interval or points to `Next`. Its entry is either
`Next` or a newly allocated state. This includes the patched split of an
unbounded repetition.

For leaves, successful `Build` establishes `Leaf_Compiled`, describing the
empty continuation or the exact byte/anchor instruction it emitted.
`Lemma_Leaf_Path` proves that this contract makes `Matches` equivalent to
`Fragment_Path` for every span and every positive path budget.

Successful `Build` also establishes `Compiled_Shape` for every constructor.
This independent structural relation inspects the allocated code interval:

- Concatenation has a boundary and middle state joining the right child,
  compiled first, to the left child.
- Alternation has two child intervals and a final split to their entries.
- `Copies_Shape` describes the mandatory copies; `Optional_Shape` describes
  each bounded optional copy and its bypass split. Every bypass exits to
  the continuation of the entire repetition. Taking another copy reduces
  the remaining upper bound by one. There is only one way to take a
  given number of nonempty copies of a literal.
- `Tail_Shape` describes either the bounded optional suffix or an unbounded
  split whose body returns to that split and whose other edge exits to `Next`.
  For an unbounded loop `Tail_Count` distinguishes the two entries.
  A zero minimum enters at the split. A positive minimum enters at the
  body, so one traversal is mandatory even when the body accepts empty.
  `Lemma_Copies_Tail_Sound` decomposes that traversal at the split.
  `Lemma_Copies_Tail_Complete` composes it with any legal remaining
  iterations. Further iterations use the same code interval.

The shape frame lemmas prove that changing instructions outside the allocated
interval preserves these certificates, including when patching the unbounded
split. The join lemmas assemble child certificates. `Compile_Tree` proves
that successful compilation has an accepting instruction at state 1 and a
root certificate with state 1 as its continuation. The compiler theorem below
uses these certificates to establish `Matches`/`Fragment_Path` correspondence
for every constructor.

## Tree contracts and span semantics

`Parse` and `Compile_Tree` have separate contracts. `Parse` proves
`Tree_Valid`: child references point backward, concatenation and alternation
have two nonzero children, repetition has a nonzero child, and finite bounds
satisfy `Low <= High`. Successful parsing returns a nonzero root. Parser frame
invariants bound every reference by the allocated prefix. `Add` proves fresh
allocation, exact node storage, and preservation of all earlier nodes.

`Compile_Tree` consumes this structural contract. Recursive `Build` calls
prove that their node arguments are live and decrease, without runtime checks
for malformed trees. Tree compilation can return only success, state-capacity
failure, or expansion-limit failure; syntax errors belong to parsing.

The independent ghost function `Matches (Nodes, Id, Text, First, Last)`
interprets tree spans. It handles empty nodes, byte sets, absolute anchors,
concatenation by a split point, alternation, and repetition. It calls neither
parser, compiler, nor simulator. Offsets are relative to the whole input,
including when the Ada string has a nonstandard lower bound.

`Repeated_Matches` permits empty mandatory copies and decrements their lower
bound. Bounded optional copies decrement the upper bound. Once the lower
bound of an unbounded repetition is satisfied, additional copies advance the
text position; empty copies are omitted. Lexicographic variants prove
termination even for nullable repeated subtrees.

`Lemma_Empty_Repetition` proves that a repetition accepts an empty span exactly
when its lower bound is zero or its child accepts that empty span.
`Lemma_Nullable` lifts this to every tree constructor: empty-span `Matches`
is equivalent to the structural `Nullable` predicate with the appropriate
absolute-anchor flags. The compiler theorem also covers these empty spans,
relating them to compiled epsilon paths.

## Nested repetitions

When the body of a repetition is itself an unbounded repetition,
`Reduced` can lower the outer upper bound. The inner language is
closed under concatenation, including for absolute assertions on the
same input. `Append_Match` peels off the first span's iterations and
`Forget_Minimum` appends the second span as optional iterations. Both
proofs allow an empty mandatory iteration. `Merge_Tail` applies the
result to consecutive copies, preserving both ends of the span.

If the outer upper bound is positive or unbounded, `One_Copy` handles
an outer minimum of zero or one. All nonempty sequences of copies
can be merged into one. Zero copies still give an empty span. If the
inner minimum is zero, the inner expression already accepts that span
at every position. `Least_Copies` retains any additional mandatory
copies by induction on the outer minimum. An upper bound of zero stays
zero. `Lemma_Reduced` states equality with the original `Matches` for
every input and span. The two directions of the compiler proof use
this equality locally at a repetition node.

## Fragment paths and simulator equivalence

`Fragment_Path (Code, Entry, Stop, Text, First, Last, Fuel)` describes a path
of at most `Fuel` instruction edges consuming exactly the span `First .. Last`.
It stops immediately at `Stop`, accepting there only when the entire span has
been consumed. It never reads or executes that continuation instruction.
Consuming edges advance one byte; split and permitted anchor edges preserve
the offset. Anchors use absolute input boundaries. Sentinel zero, dead
instructions, and accepting instructions cannot be traversed. The ghost
`Path_Steps` counter is a mathematical nonnegative integer (`Big_Natural`);
termination decreases this counter and never assumes that an edge consumes a
byte. Its uses are static ghost code, erased in both executable build modes.

The following lemmas are proved:

- `Lemma_Path_Monotone`: increasing the budget preserves a path.
- `Lemma_Path_Frame` is a standalone theorem. Changing code outside a
  closed fragment preserves its paths, including when the continuation
  instruction changes. The compiler uses the shape frame lemmas directly.
- `Lemma_Path_Compose`: a path through a closed fragment to its continuation
  composes with a path from that continuation, with the sum of the budgets.
  Mathematical budgets avoid an artificial machine-integer ceiling when
  composing witnesses. `Closed_Interval` describes internal code intervals,
  so the lemma also applies to child fragments inside a larger program.
- `Lemma_Path_Decompose`: a path through the same boundary yields a span split
  and two path budgets that partition the original budget. This establishes
  the reverse direction of composition, including empty spans and cycles.
- `Lemma_Path_States`: a path from a state active at `First` leaves its endpoint
  active at `Last` in `Model_States`.
- `Lemma_Path_Accepts`: a path from a valid program's entry to a live accepting
  state implies `NFA_Accepts` and the corresponding `Search` or `Full_Match`
  result. Whole matching requires span `0 .. Text'Length`; search permits any
  span within the input.
- `Lemma_Accepts_Path`: conversely, NFA acceptance constructs an accepting
  state, span, and path witness. Its budget is at most
  `Last * (State_Count + 1) + State_Count`.

The reverse construction (`Lemma_Reach_Prepend`) follows epsilon predecessors
back to a boundary seed, then consuming predecessors back to the previous text
boundary. It carries a valid suffix to an accepting state. That accepting
state has no outgoing edges, so it cannot be traversed earlier in the prefix.
Search may stop reconstruction at an entry-state restart; whole matching must
reach the initial boundary. Its lexicographic variant decreases the text
offset or the remaining epsilon steps.

Thus the path relation and the simulator model agree on acceptance for valid
programs. `Fragment_Path` is independent of the simulator. The bridge proof
reuses the already proved `Closure` contract to establish that `Model_Closure`
is closed and contains its seeds; this does not change either semantic model's
definition.

## Tree compiler correctness

For every `Tree_Valid` tree, root and input text, successful `Compile_Tree`
establishes:

- `Full_Match (P, Text) = Matches (Nodes, Root, Text, 0, Text'Length)`;
- `Search (P, Text)` iff some span `First .. Last` matches the root, with
  `0 <= First <= Last <= Text'Length`.

`Tree_Accepts` states these two interpretations. `Lemma_Compiler_Correct`
proves equivalence to `NFA_Accepts` and the executable matching functions from
the compiler's structural guarantees. `Compile_Tree_For_Text` applies that
theorem to an actual `Compile_Tree` call for an arbitrary supplied text. Its
contract keeps state-capacity and expansion failures separate from success.

`Shape_Parts`, `Copies_Parts` and `Optional_Parts` extract construction
witnesses. The four `Lemma_*_Closed` procedures prove that every fragment's
edges stay inside its interval or reach its continuation, and that its entry
is internal or the continuation. These are derived from the structural
certificates, including certificates for subintervals of the final code.

`Lemma_Shape_Sound` extracts a tree match from a stopping path. Concatenation
decomposes at the child boundary; alternation follows the selected split.
Repetition uses separate lemmas for mandatory copies and the optional or
unbounded suffix. Mandatory empty copies remain mandatory. On an unbounded
loop, a nonempty body provides the advancing span witness required by
`Repeated_Matches`; an empty body is discarded because the recursively proved
suffix already matches the same span. Induction decreases the path budget even
when the text offset does not advance. Anchors retain their absolute offsets.

`Lemma_Shape_Complete` constructs a finite stopping-path witness from a tree
match. It composes child paths and includes the required split edges. Mandatory
copies decrease their count, bounded optional copies decrease their upper
bound, and extra unbounded copies decrease the remaining text span. Thus empty
mandatory copies and nullable unbounded bodies both terminate without assuming
that every copy consumes a byte. Mathematical budgets can always be added;
the executable compiler and simulator retain their original bounded storage.

The final acceptance argument uses the fact that the root fragment has no
accepting instruction: state 1 is the only live accepting state. The existing
path/simulator bridge then supplies both directions of the theorem.

## Lexical grammar refinement

The executable parser uses separately contracted scanners. Their static
models read pattern bytes directly and call neither the scanners nor `Parse`:

- `Decimal_Digits`, `Decimal_Value` and `Numeral_End` define a maximal decimal
  numeral. The value recurrence saturates at 256; `Lemma_Decimal_Saturated`
  proves that further digits cannot turn overflow into an accepted bound.
  `Scan_Number` succeeds exactly when the numeral is nonempty and at most 255,
  and returns its exact value and endpoint. Failure has either a missing-digit
  or an overflowing-prefix witness. Leading zeros remain valid.
- `Class_Unit_Valid`, `Class_Unit_End` and `Class_Unit_Byte` specify literal and
  escaped class bytes, excluding recognizable POSIX class/collation syntax.
  `Class_Piece_Valid` adds optional ordered inclusive ranges. The corresponding
  scanners succeed exactly when these predicates hold and return exact bytes
  and endpoints.
- `Class_Tail_Valid`, `Class_Tail_End` and `Class_Tail_Has` give a recursive
  class grammar and its byte membership. A first `]` belongs to the first
  piece; a subsequent unescaped `]` closes the class. `Range_Follows` states
  when a hyphen introduces a range. `Class_Syntax` adds the opening bracket,
  optional negation, closing endpoint, and membership for all 256 bytes.
  `Scan_Class` proves both acceptance and rejection, as well as exact set
  construction. Its iterative union invariant relates the accumulated set
  and remaining class suffix to the complete class; negation complements it.
- `Bounds_Valid`, `Quantifier_Valid` and `Quantifier_Model` specify `*`, `+`,
  `?`, `{n}`, `{n,m}` and `{n,}`, each with an optional lazy suffix.
  `Quantifier_End` extends the token by one byte when the next byte is `?`.
  The model uses the same lower and upper bounds and unboundedness flag
  for either preference. `Scan_Quantifier` proves exact agreement with
  these fields and the endpoint. Missing delimiters, missing or oversized
  numerals and descending bounds reject.
- `Leaf_Valid` and `Leaf_Syntax` cover literal bytes, dot, absolute anchors,
  classes, and the restricted set of outside-class escapes. `Scan_Leaf`
  proves exact node kind/byte set and endpoint, and rejects exactly the invalid
  leaf starts within its caller precondition.

All spans are offsets, including for strings ending at `Integer'Last`. The
scanners produce only `Success` or `Syntax_Error`; node/state/expansion limits
belong to their callers. The parser retains its existing error propagation
when an allocation failure precedes a malformed leaf. These contracts describe
one token from a supplied boundary, not acceptance of the entire pattern.

## Successful parser grammar refinement

`Grammar (Pattern, Nodes, Id, First, Last, Level)` relates pattern spans to
syntax trees using four precedence levels:

```text
expression ::= term | expression "|" term
term       ::= empty | factor | term factor
factor     ::= atom | atom quantifier ["?"]
atom       ::= leaf | "(" expression ")"
```

Leaves and quantifiers use the independently specified lexical relations.
The empty term requires an empty node. Concatenation, alternation and
repetition require the corresponding node kind and child derivations;
grouping wraps an expression without allocating a node. The lexical walk
and syntax continuation consume the lazy suffix as part of one token.
A repeated factor's child must derive an atom, so another postfix quantifier
requires grouping.
The grammar calls neither `Parse` nor any executable scanner. Its recursive
variant decreases the node identifier, pattern-span length, or precedence
level; grouping decreases the span even when it retains the node identifier.

`Lemma_Grammar_Frame` and `Lemma_Frame_Syntax_Frame` prove that preserving a
tree's allocated prefix preserves its existing grammar derivations.
`Same_Node` includes equality of the byte sets. For a class leaf the
same slot number alone would say nothing about the bytes stored there.
`Add` applies these lemmas to the active frames when it allocates a fresh node.

Each active parser frame has static ghost pattern offsets for its start,
current term start, and flushed-term endpoint. `Frame_Syntax` relates its
expression, term and pending atom to those spans. An expression prefix ends
at an actual alternation separator. `Flush_Atom` runs before entering
a group. As a result a suspended frame has no pending atom, and only
its expression and term need to be saved. `Frame_At` presents both
the current frame and its suspended parents to the proof as complete
frames. Restoring a parent supplies the completed child as its new atom.
Suspended frames end at the following opening parenthesis. `Frame_End` uses
the next frame's start only on a suspended frame, so a stack of size one
also satisfies its precondition. The ghost cursor marks
the boundary whose frame derivation is established while a scanner advances
the executable cursor over the next token.

`Flush_Atom` proves concatenation of the term and pending atom. `Flush_Term`
proves the empty term or joins the completed term to the expression prefix.
The main loop proves opening/closing groups, alternation, leaf attachment,
and attachment of a single quantifier. The successful `Parse` postcondition
establishes `Grammar` for the root over the complete pattern, in addition
to `Tree_Valid` and a nonzero root.

`Lemma_Leaf_Grammar` turns the scanner's `Leaf_Syntax` certificate and
the freshly allocated node into the atom derivation. This separates the
lexical proof from the parser stack invariants.

## Parser completeness and structural syntax rejection

`Pattern_Valid` is an independent byte-only syntax predicate. Its recursive
`Syntax_Continuation` model consumes maximal lexical tokens, tracks the number
of unmatched opening parentheses, and distinguishes no pending atom, a plain
atom, and an already quantified atom. End of pattern requires zero unmatched
parentheses. Closing groups and alternation accept empty contents; a postfix
quantifier requires a plain atom. Classes and escapes consume their lexical
spans, so punctuation inside them has no structural effect. The model calls
neither `Parse` nor its scanners and contains no allocation or capacity state.
Its termination variant is the remaining pattern length.

`Lemma_Grammar_Continuation` proves by induction on the existing `Grammar`
relation that a derived span can precede any compatible valid continuation.
Atoms leave a plain atom; factors may leave a quantified one; terms and
expressions may also be empty. These continuation hypotheses compose across
concatenation and alternation and discharge grouping and quantifier attachment.
The induction follows the grammar's node/span/precedence variant, including
empty left terms and groups that allocate no node. `Lemma_Grammar_Valid`
specializes it to a complete expression followed by the end of the pattern.
Thus the independent grammar justifies byte-only validity.

The executable parser checks `Token_Valid` at the end of each token
branch and uses it as a loop invariant. It relates frame bounds and
syntax to the remaining resource requirement. For an initially valid
pattern, every successful step preserves a valid continuation at the
current cursor, group depth and pending atom. Each structural and
lexical error branch contradicts that invariant. Allocation and flushing
can introduce only `Node_Limit`. An error in a leaf can still override
an earlier allocation failure.

`Parse_Complete` takes an arbitrary valid tree deriving the complete pattern,
proves `Pattern_Valid`, and calls the actual `Parse`. Its postcondition permits
only `Success`, `Node_Limit`, or `Pattern_Too_Long`; success retains the existing
grammar derivation for the returned tree. Consequently `Syntax_Error` excludes
any complete derivation in the modeled tree type. This closes parser
completeness and structural syntax rejection, with explicit resource failures.
An invalid pattern may still hit a resource limit before its error is reached.
The exact parser requirement above applies to syntactically valid patterns
within the byte limit.

All added definitions, lemmas and loop certificates are static ghost code.

## Derivation-independent pattern matching

`Pattern_Matches (Pattern, Text, First, Last)` requires byte-only syntax
validity and interprets the pattern directly. It calls neither `Grammar`,
`Parse`, `Compile`, nor any executable scanner, and constructs no tree.
`Pattern_Accepts` applies it to the whole text or existentially to any span.

The independent `Walk` model consumes maximal lexical tokens while tracking
group depth and the last top-level alternative, atom, and quantifier positions.
Classes and escapes consume their complete token, so embedded punctuation
cannot become a structural separator. Nested groups preserve the outer
positions. `Lemma_Walk_Join` proves composition at a reached token boundary;
`Lemma_Grammar_Walk` proves that every grammar span reaches its endpoint with
balanced depth and the appropriate outer boundaries.

`Denotes` uses those deterministic positions to interpret precedence. It splits
expressions at their last top-level bar and terms at their last factor, applies
the lexical quantifier bounds to atoms, and interprets group contents
recursively. Leaves read the independently modeled byte sets and absolute
anchors. `Repeat_Denotes` permits empty mandatory and finite optional copies;
extra unbounded copies advance the text position. Its decreasing pattern span,
precedence, repetition bounds, and text span establish termination without a
fuel cutoff or an assumption that repeated atoms consume bytes.

`Lemma_Denotation` proves equality to `Matches` for every grammar level and
pattern/text span. The grammar induction fixes the denotation's split positions;
`Lemma_Repeat_Denotation` supplies repetition congruence, including nullable
atoms. An empty left term is eliminated using the empty-span identity. This
case matters: the grammar can derive `a` with a leaf or with a concatenation of
an empty node and that leaf. The theorem proves semantic equality without
requiring identical tree shapes, node identifiers, or unused nodes.

The public parser lemmas expose the result without unfolding the grammar:

- `Lemma_Grammar_Matches`: every complete derivation agrees with
  `Pattern_Matches` on any supplied text span.
- `Lemma_Derivation_Independent`: any two complete derivations of the same
  pattern agree on that span.
- `Lemma_Grammar_Accepts`: the tree's whole/search interpretation equals
  `Pattern_Accepts`.

## Simplifying repetitions

### Adjacent runs

`Coalescing.Combine` walks back from the end of a concatenation,
skipping byte tests, empty terms and anchors. If the preceding two
terms repeat the same byte set, it can replace them by a single run.
This applies to both `A B` and `(X A) B`, where `X` can be an
arbitrary prefix. It considers just this pair. The replacement
requires the new minimum and any finite maximum to fit in 0 to 255.

`Lemma_Bytes` proves that a repetition of a byte test matches exactly
the spans of permitted length whose bytes pass the test. Each copy
advances by one, even in the unbounded case. The lower bounds add,
as do the upper bounds unless either term is unbounded.
`Lemma_Unit` describes each run using a common byte set. This lets
us compare runs across trees that store the same set at different
indices. `Lemma_Pair` proves this in both directions. For the reverse
direction `Boundary` constructs a split. It leaves at least the
second minimum after the split and assigns as much as possible of
the rest to the first run. Each run stays within its own bounds.

The transformation reuses a concatenation node for the new repeat.
`Lemma_Frame` preserves every match of the prefix, which uses only
earlier nodes. `Lemma_Combine` changes the grouping while keeping
the split after the prefix. `Lemma_Span` restores each suffix term.
The proof covers every span and both matching modes. Each of the
two simplifications has an `Original` function. The facade applies
them in reverse order to recover the parser's grammar certificate.

### Fixed or delimited spans

`Counted.Simplify` recognizes a left-associated concatenation beginning
with `^`, with a fixed number of byte tests on each side of a single
eligible repetition. The end must be fixed by `$` or by a final literal
excluded from every preceding byte test. The compiler replaces the
repetition with a star and records a condition on the length up to
that boundary. A separate rule covers a zero-minimum prefix. Other
trees remain unchanged.

- For a finite upper bound above one, `Word_Size` recognizes bodies of
  fixed positive width up to 255 bytes. These include byte tests,
  concatenations and alternatives whose branches have equal widths.
  `Lemma_Body` proves that every accepted span has that width and that
  simplification preserves the body. `Lemma_Finite` removes one copy
  at a time. The star itself requires a whole number of copies, so the
  length of the repeated part must lie between `Low * Size` and
  `High * Size`. The star and this condition together also suffice.
  `Copy_Count` and `Unit_Size` bound both operands by 255, so these
  products and the sums formed when adding a copy are at most 65,025.
- For some compound stars, `Describe` finds a common alphabet and a
  width. `Lemma_Word` proves that the body accepts every word of that
  width over the alphabet. Either the width is exact or it is one and
  every accepted word uses only that alphabet. The former requires a
  multiple of the width. In the latter case the one-byte words suffice
  to form any run. `Lemma_Star` proves both directions, including the
  empty run. Examples are `^([ab][ba])*c$` and `^(a|aa)*b$`.

`Original` restores the changed child and quantifier fields. The
simplifier proves pointwise equality with the pre-state.
`Lemma_Same_Nodes` composes the two restoration results through their
common intermediate tree, including the alphabet at each node.
The parser's `Lemma_Grammar_Frame` transfers the grammar derivation.
`Lemma_Prefix` lifts run equivalence over the surrounding byte tests.
`Lemma_End` fixes the end at the input length. In the delimited case,
`Lemma_Last_Byte` peels off the final literal and `Lemma_Excludes`
proves it cannot occur in the matched prefix. Hence it must be the
first occurrence in the input, even after simplification.
`Lemma_Boundary` proves that the scan can stop after inspecting
the last legal delimiter position. `Lemma_Span` combines the cases.
`Lemma_Anchored` lifts this equality to **every** input span. The same
length test works for the whole input and for any substring because
the anchors or delimiter fix both boundaries.

A finite repetition with minimum zero can also start the pattern
without a start anchor. `Find_Leading` walks the left side of the
concatenation iteratively and proves agreement with `Leading`. The
repeated body must have fixed positive width. Every following factor
must be a byte test or an end assertion. Let `d` be the number of
following bytes. For a candidate span from `i` to `j`, `Lemma_Leading`
proves two facts.

1. The original accepts the span exactly when the star accepts it
   and `j - i` satisfies the length test. Whole matching therefore
   checks the input length.
2. Whenever the star accepts the span, the original accepts the
   shorter or equal span from `j - d` to `j`. This choice uses zero
   copies and preserves any end assertions. Thus search needs no
   length check. The longer span itself may exceed the original bound.

`Lemma_Equivalent` combines these cases into equality of `Tree_Accepts`
in each mode after applying the appropriate guard. The optional-prefix
argument relies on a Boolean API. It would not in general preserve
the preferred match span.

## Composition

`Compiled_From (P, Pattern)` pairs the parse and simplification
certificate with `Tree_Compiled` and the exact guard stored in `P`.
No syntax tree survives in the executable program.
`Lemma_Compiled_Match` applies `Lemma_Compiler_Correct` to the
simplified tree, `Counted.Lemma_Equivalent` to account for the guard,
`Coalescing.Lemma_Equivalent` to restore adjacent runs and
`Lemma_Grammar_Accepts` to obtain the byte-only result.
`Compile_For_Text` is a convenience theorem that calls the executable
`Compile` followed by this same lemma.

## Proof and execution boundary

The recursive semantic model, its lemmas, queue certificates, and compiler
preservation snapshots use `Ghost => Static` or `Static` assertions. GNATprove
checks them, including termination. Neither release nor assertion-enabled
binaries execute them. `Spark_Re_Proof` also isolates the dependency on
arbitrary-precision path lengths. The binder can omit elaboration of
the big integer runtime in clients of the library.
Ordinary executable contracts remain enabled in the
checks build. There is no `pragma Assume`, imported proof axiom,
proof suppression or library body excluded from SPARK. The result relies
on the toolchain's SPARK semantics and its model of library operations
such as big integer arithmetic. No external theorem or translation is
an input to the proof.

The packages use `Always_Terminates`. The annotation is repeated on
nested procedures where needed. Two loops have lexicographic progress.
`Try_At` decreases the pair of bytes left and steps left. `Accelerate`
increases the pair of input offset and current byte label. The second
component can restart when the first changes. `Rank (X, Y)` encodes
the pair as `X * (Natural'Last + 1) + Y` with all operands widened to
`Long_Long_Integer` before any arithmetic. Each unit of `X` outweighs
the largest change in `Y`. With 32-bit `Integer` the rank is at most
`2**62 - 1`. Using one variant also lets GNATprove FSF 16 report
the proved claims for both loops under `--assumptions`.

Proof runs at `--level=4`, which uses cvc5, Z3 and Alt-Ergo.

Run `make flow` and `make prove` for the default instance,
`make prove-generic` for symbolic limits and `make prove-client` for the public
client. `make prove-front` covers the independent shared
CLI decisions. `make test` and `make test-contracts` include the two
reported Regpat regressions, tests for stale inverse indices, and
differential tests in both modes.

Several entities prune their own proof context with `Hide_Info` on expression
function bodies. `Numeral_End` is hidden by default and disclosed only by its
step lemma. In addition, the witness searches over compiled code intervals
carry the shape certificates without inspecting them: `Lemma_Concat_Preserve`,
`Lemma_Repeat_Preserve`, `Shape_Parts`, `Copies_Parts` and `Lemma_Repeat_Join`
hide the recursive `Compiled_Shape`, `Copies_Shape`, `Optional_Shape` and
`Tail_Shape` definitions, and `Bounds_Valid` hides `Decimal_Digits`, whose
digit spans are already certified by `Numeral_End`'s postcondition. Hiding is
decided per verified entity, so `Lemma_Shape_Preserve` is a dispatch over three
case lemmas plus the leaf case, which is the one place that still unfolds a
certificate. `Lemma_Grammar_Accepts` hides `Matches` and `Pattern_Matches`: its span
quantification needs only their proved equality, not either recursive
definition. `Lemma_Compiled_Match` and `Lemma_Equivalent` also hide the
body of `Matches`. They rely on the proved equivalences between layers.
`Lemma_Pair` uses the representation of a byte run in `Lemma_Unit`
with the body of `Matches` hidden. `Lemma_Filter` hides `Joined`.
Any function of the pair suffices for correctness.
`Lemma_Same_Targets` needs only the pointwise premise about
`Consumes_To`, so it hides that function's body. `Lemma_Step_Equal`
can establish that premise for equal views without unfolding
`Matches_Byte`. Both `Match_Block` and `Lemma_Path_Fits` use
the word lemmas with the body of `Word_Fits` hidden.
`Next_Byte` relies on the contracts for byte tests and for the
pair of initial bytes. It hides `Members` and `Hit`.
`Preserve_Frames` and the parser facade pass `Same_Node` to the
grammar lemmas without opening the alphabet comparison.
These annotations restrict the facts available to the prover.

The library project verifies the default `Regex` instance. A separate
[instance](../tests/verify_budgets.ads) checks the same implementation
with symbolic bounds. It uses two independent, parameterless functions
from [Proof_Budgets](../tests/proof_budgets.ads). Each returns a
`Positive` with `Global => null`, so neither bound depends on variable
input. The functions have ordinary Ada bodies, verified separately.
Their contracts expose no particular values. The proof inside the
generic must work using only the two positive bounds. This concerns
the source-level algorithm. An actual instantiation must also fit the
target's object and stack limits. Client calls still need verification.

### Symbolic parser checks

On 25 December 2026 the pinned prover discharged all 9,329 checks
in the default library, including the `Run_With` loop invariant. The
60-second `make prove-generic` run discharged 9,684 of 9,687. All
three timeouts were preconditions of `Lemma_Grammar_Frame` in
`Lemma_Frame_Syntax_Frame`. They concern the agreement of the
stored nodes and their byte sets through `Limit`. At 180 and 480
seconds the call at line 2893 still timed out. Splitting by execution
path proved all 12 checks in this routine. The following
command rechecks the entire affected lemma on the same instance in
a separate directory. Use it alongside the full generic run. Check
that any open checks from the latter are confined to this routine.

```sh
../../tools/gnatprove -P tools.gpr --subdirs=frame \
  -u verify_budgets.ads proof_budgets.adb --level=4 --timeout=15 \
  --limit-name=Lemma_Frame_Syntax_Frame --proof=per_path:all \
  --counterexamples=off --warnings=error --checks-as-errors=on \
  --report=fail --output=oneline --assumptions -j8
```

### Resource assumptions

Stack capacity, generated machine code, file handling and the cost
model are outside the proof.
With `s` compiled states and `n` input bytes, each closure visits at most
`s` states and the sparse set needs space proportional to `s`.
The direct search budget, bounded lookahead and single fallback keep
worst-case matching work in `O((n + 1) * s)`. Workspace initialization
is paid once per reusable matcher or once on entering one-shot
simulation.

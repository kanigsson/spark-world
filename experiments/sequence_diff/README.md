# Generic sequence comparison in SPARK

Instantiate `Sequence_Comparisons` once for a definite element type. Matching uses
element equality, which must be an equivalence relation. Provide a value for
unused buffer slots and a deterministic hash consistent with equality. The value is also a legal input symbol, and the
hash may collide. Clients that need only distances or exact scripts can
instantiate the individual packages without supplying a hash.

```ada
function Hash (C : Character) return Natural is (Character'Pos (C));
package D is new Sequence_Comparisons (Character, ' ', Hash);

A : constant D.Edits.Sequence := "kitten";
B : constant D.Edits.Sequence := "sitting";
S : D.Edits.Script (1 .. A'Length + B'Length);
Last : Natural;
--  In the executable part
D.Shortest.Myers (A, B, S, Last);
--  D.Edits.Apply (S (1 .. Last), A) = B. Edit_Cost is 5.
--  D.Distances.Ukkonen (A, B, 3) = 3.
```

| Entry point | Result and guarantee |
|---|---|
| `Correspondence.Analyze` | All ways a shortest script can consume a given source element, including every possible deletion gap. |
| `Shortest.Probe` | Exact deletion and insertion counts within an edit budget, or proof the optimum exceeds it. |
| `Bands.Analyze_Band` | The same crossing flags as the full table, storing only reachable diagonals. |
| `Correspondence.Analyze_All` | The global minimum distance and every keep and deletion choice for every source element. |
| `Dense_History.Advance`, `Banded_History.Advance` | All possible parent positions of one tracked element and whether it can originate here. |
| `Shortest.Myers` | A replayable script with the minimum number of insertions and deletions. |
| `LCS.Hirschberg` | Increasing pairs of equal elements, as long as any common subsequence. |
| `Readable.Diff`, `Anchors.Patience` | A replayable script retaining a longest ordered chain of mutually unique anchors in each untrimmed region. |
| `Readable.Diff`, `Anchors.Histogram` | A replayable script anchored on a longest matching run through any minimum-frequency seed in each untrimmed region. |
| `Bit_Vectors.Compile`, `Distance` | A reusable multiword pattern and its exact unit-cost Levenshtein distance to each target. |
| `Distances.Ukkonen` | The exact Levenshtein distance through the given limit, or `Limit + 1` above it. |
| `Alignments.Align`, `Needleman_Wunsch` | A maximum-scoring global path between the full input endpoints. |
| `Alignments.Align`, `Smith_Waterman` | A maximum-scoring local path over all starts and ends, including the empty alignment. |

`Distances.Reference` computes either edit metric from the grid recurrence
using one score row. A substitution costs one in Levenshtein and two in
insertion/deletion distance. The alignment methods take signed match and
mismatch scores and a nonnegative linear gap penalty. They return a score,
start, finish and the forward moves in `Path (Item.First .. Path'Last)`.

Script and readable-map inputs start at 1. Distance, LCS and alignment inputs
may have arbitrary positive lower bounds. Matched pairs are one-based offsets
within each input. Alignment endpoints count consumed elements, starting at
zero. Each input length is bounded by `Edits.Max_Length` (`Natural'Last / 4`).
For scripts and alignment paths supply a buffer of length `A'Length + B'Length`.
For Hirschberg supply `min (A'Length, B'Length)` pair slots. Caller-provided
buffers start at 1. Scratch arrays and recursive calls also need runtime
storage, especially on dissimilar inputs.

The [three-way merge experiment](MERGE.md) combines the possible keeps
from two comparisons to find alternative clean outputs and conflicts.

## Which matches are forced?

A shortest script from `"a"` to `"aba"` can keep the source at target
offset 1 or 3. A single traceback chooses one. Ask for the complete set
with [Correspondence](src/sequence_diffs-distances-correspondence.ads).

```ada
A : constant D.Edits.Sequence := "a";
B : constant D.Edits.Sequence := "aba";
Cut : D.Correspondence.Choices (0 .. B'Length);
Distance : Natural;
--  In the executable part
D.Correspondence.Analyze (A, B, 1, Cut, Distance);
--  Distance = 2. Only Cut (1).Keep and Cut (3).Keep are true.
--  D.Correspondence.Classify (Cut) returns Ambiguous.
```

The source argument is a one-based offset even on a slice. `Cut (J).Keep`
pairs it with target offset J. `Cut (J).Delete` deletes it after exactly J
outputs. Deletion before any output uses J = 0. The classification counts
distinct keep destinations and records whether any deletion is possible.

| Classification | Keep destinations | Deletion possible |
| --- | ---: | --- |
| Forced | 1 | No |
| Ambiguous | 2 or more | No |
| Optional | 1 or more | Yes |
| Deleted | 0 | Yes |

For source length M and target length N, one `Analyze` call takes
O((M + 1)(N + 1)) time and O(N + 1) workspace. For multiple positions,
`Analyze_All` computes all M rows in the same asymptotic time.

```ada
Map : D.Correspondence.Table (1 .. A'Length, 0 .. B'Length);
--  In the executable part
D.Correspondence.Analyze_All (A, B, Map, Distance);
for X in Map'Range (1) loop
   D.Correspondence.Read_Row (Map, X, Cut);
   --  Classify (Cut) or inspect Map (X, J) directly.
end loop;
```

The caller owns the table. It takes two bits per cell on GNAT, about
24 MiB for two 10,000-line files. Allocate large tables on the heap.
The algorithm uses one additional score row. During the forward sweep
each table row stores the changes in prefix cost from one column to
the next. [Advance](src/sequence_diffs-distances.adb) proves the change
lies in −1 .. 1. During the backward sweep, the cost at column zero is
known, so each row can be decoded left to right. The algorithm combines
each recovered prefix score with the current suffix score and overwrites
the same two bits with the keep and delete flags.

### Narrow edits

For similar inputs, use `D.Shortest.Probe (A, B, Budget, Found, P, Q)`.
On success every shortest script deletes P elements and inserts Q.
Allocate `D.Bands.Band (0 .. A'Length, -P .. Q)` when P + Q fits
`D.Bands.Max_Distance` and the table fits the caller's memory budget.
Pass it to `D.Bands.Analyze_Band (A, B, Map)`. The result of
`D.Bands.Get (Map, X, J)` has the same meaning as the dense entry at
(X, J), including two false flags outside the band. To report a row,
only visit columns max(0, X − P) through min(N, X + Q). `Classify`
accepts that slice with its original column indices.

The probe uses the Myers rolling frontier. Traceback serves as a ghost
witness for its contract. For distance D = P + Q the two sweeps take
O((M + 1)(D + 1)) time. Each band cell stores a 14-bit prefix score and
two flags. One extra row holds the suffix costs. A score that cannot
reach the other corner within D edits is represented by D + 1. The
[CLI](../../apps/spark_diff/cli/line_query.adb) chooses the budget before
the search and falls back to the packed table for wider changes.

To time classification of every source offset on the same inputs, run
these commands after `make test`. Use `reverse` for the second workload.
Both commands include reading or computing each row and classifying it.
The repeated single-query baseline takes cubic time on equal-length inputs.

```sh
bin/measure per_line 256 5 near
bin/measure all_lines 256 5 near
```

The following release measurements are medians of five processes per
method on a Ryzen 9 3950X with GNAT Pro 28.0w (GCC 16.2.1, `-O2`).
The timed region covers the Ada character algorithms and classification.
File access, line interning and printing are outside it. Runs per sample
were 64, 1, 1 for `per_line` and 576, 36, 9 for `all_lines`, respectively.
The order alternated between samples. Both methods gave the same checksums.

| Length | Near, repeated queries | Near, batch | Reversed, repeated queries | Reversed, batch |
| ---: | ---: | ---: | ---: | ---: |
| 64 | 0.962 ms | 0.099 ms | 0.945 ms | 0.100 ms |
| 256 | 59.54 ms | 1.52 ms | 59.76 ms | 1.53 ms |
| 512 | 467.94 ms | 6.19 ms | 468.76 ms | 6.26 ms |

See the [Lean bridge](lean/README.md) for the proof that the minimum over
the cut gives precisely the choices on shortest paths. Try the
[line query and witness patches](../../apps/spark_diff/README.md#following-one-line)
on real files.

## Following an element through history

Compare the newer sequence A to its parent B. Mark the selected offset
in a packed set. For example, either copy of `a` could be the new one.

```ada
A : constant D.Edits.Sequence := "aa";
B : constant D.Edits.Sequence := "a";
Map : D.Correspondence.Table (1 .. A'Length, 0 .. B'Length);
Active : D.History.Positions (1 .. A'Length) := [True, False];
Parents : D.History.Positions (1 .. B'Length);
Distance : Natural;
Introduced : Boolean;
--  In the executable part
D.Correspondence.Analyze_All (A, B, Map, Distance);
D.Dense_History.Advance (Map, Active, Parents, Introduced);
--  Introduced and Parents (1) are both true.
```

Record this revision if any active row permits deletion. Pass the union
of all possible keeps (`Parents`) to the next comparison, even when
`Introduced` is true. Every position is an alternative for **one** element.
Keep independent queries separate. Use the full input lengths for the two
sets and a map computed on that same pair. A band uses
`D.Banded_History.Advance` with the same arguments.

After building the map once, each query scans M source positions and
N + 1 columns for each active row, including in the banded version.
The [Lean bridge](lean/README.md) proves the composition rule for any
finite history. The [Git client](../../apps/spark_diff/README.md#tracing-a-line-in-git)
illustrates how to handle a history that ends with positions still live.

## Algorithms and proofs

* **Exact Myers** tracks the furthest matching run after each pair of deletion
  and insertion counts. A rolling frontier discovers the optimum depth. A
  second pass records the predecessor rectangle for traceback. For a result
  with P deletions and Q insertions, traceback uses (P + 1)(Q + 1) entries.
  A ghost LCS witnesses that the search reaches the target by the grid minimum.
  `Lemma_Script_Bound` compares the optimum with any replayable script.
  `Shortest.Optimal_Matches` and `Shortest.Optimal_Script` take a depth
  cap and use Hirschberg beyond it. The rolling frontier has at most
  depth + 1 counters. The traceback rectangle is on the heap.
* **Adaptive depth.** Pass `Shortest.Adaptive_Depth (M, N)` for the
  [CLI](../../apps/spark_diff/) policy. Start with half the shorter length,
  clamped to 256 through 4,096. If the gap G = |M − N| exceeds this
  depth, return zero. Otherwise choose the largest reachable depth D
  within the cap for which (1 + (D − G)/2)(1 + (D + G)/2) fits in
  2²⁰ counters. These factors are the traceback dimensions in increasing
  order. Both grow with depth, so earlier stops fit too. Equal lengths
  allow 2,046 edits. A skewed change can fit more at the same memory cost.
  Supplying a fixed depth instead controls the time and memory tradeoff
  and can select a different shortest script.
* **Bounded Myers.** The separate legacy `Edits.Diff` accepts a bounded
  workspace and returns a conditional minimality certificate. The CLI uses
  this mode by default.
* **Hirschberg** bisects the source and carries the column at which an optimal
  path crossed the middle row. It releases the row before recursively
  reconstructing the two rectangles. Time is quadratic in the two lengths,
  with one row linear in target length and a logarithmic recursion stack.
  `Lemma_Length_Bound` accepts an arbitrary competing common subsequence.
* **Patience and Histogram** first keep the maximal common prefix and remaining
  common suffix, then recurse between anchors. Patience classifies equal elements,
  finds pairs unique on both sides, and selects a longest increasing chain with
  binary searches. Its pile numbers bound the length of every competing chain.
  Histogram considers every matching seed pair at the lowest positive source
  frequency, up to 64. It chooses a longest contiguous match through those
  seeds. On equal spans it prefers the earliest target seed. For that seed,
  the last source occurrence wins if it attains the maximum length. Otherwise,
  the first maximum wins. It reuses the last matching run on each
  alignment diagonal when a seed falls inside it. Anchorless gaps use an optimal
  script with a 64-edit Myers search budget and linear-space fallback. Both modes
  expose their keeps through `Readable.Match` and `Chosen_Matches`. Exact
  hunk placement can differ from Git. [Git Patience](https://github.com/git/git/blob/master/xdiff/xpatience.c) · [Git Histogram](https://github.com/git/git/blob/master/xdiff/xhistogram.c)
* **Myers bit vectors** propagate horizontal score differences across 64-bit
  blocks. A per-block dictionary supports arbitrary alphabets with at most
  64 equality comparisons per lookup. The proof relates the individual bits,
  carries and final partial word to the scalar Levenshtein recurrence.
  [Myers, 1999](https://doi.org/10.1145/316542.316550)
* **Ukkonen** updates one band of at most `2 * Limit + 1` cells in place.
  The difference in prefix lengths lower-bounds every path outside the band.
  A length difference above the limit returns before allocating the band.
  A row with no surviving cell rules out every continuation and ends the search.
  [Ukkonen, 1985](https://www.cs.helsinki.fi/u/ukkonen/InfCont85.PDF)
* **Needleman–Wunsch and Smith–Waterman** retain one score row and a two-bit
  predecessor per cell. The ghost recurrence specifies optimal endpoint
  scores. `Follows` checks the returned forward path and its exact weight.
  The local result also bounds the score at every grid endpoint.

## Reproduce

```sh
make build
make test
make test-contracts
make prove
make test-bridge  # Lean 4 on PATH or set LEAN
make differential PYTHON=/path/to/python
make bench
make bench-oracles PYTHON=/path/to/python
```

The proof target analyzes the SPARK-enabled character instantiations on
arbitrary inputs satisfying their contracts. The application additionally
proves the exact and budgeted script engines for natural line IDs. The native
smoke test instantiates the facade with a record type and a colliding hash.
The differential target requires RapidFuzz, Biopython and Git. The Linux
benchmark reports input construction, pattern compilation, comparison time,
input throughput, and per-process high-water resident memory separately.

## Measurements

These are release medians for two 1,536-element inputs on a Ryzen 9 3950X
with GNAT FSF 16.1. The near input repeats seven symbols and substitutes every
53rd symbol. The reversed input uses an 83-symbol alphabet. Each measurement
uses five processes with twelve comparisons per process. Peak RSS includes
the Ada process and the output. Ukkonen uses a cutoff of 28 in both cases.

| Method | Near, ms | Reversed, ms | Near peak, KiB | Reversed peak, KiB |
|---|---:|---:|---:|---:|
| Exact Myers | 0.0378 | 30.5447 | 2096 | 10440 |
| Hirschberg | 10.3347 | 9.3848 | 2076 | 2076 |
| Patience | 0.0751 | 9.4836 | 2240 | 2280 |
| Histogram | 0.0712 | 0.2365 | 2176 | 2172 |
| Scalar Levenshtein | 8.4735 | 8.5515 | 2072 | 2044 |
| Myers bit vectors | 0.3438 | 0.6245 | 2116 | 2084 |
| Ukkonen | 0.2894 | 0.0045 | 2064 | 2052 |
| Needleman–Wunsch | 16.6550 | 15.3627 | 2712 | 2644 |
| Smith–Waterman | 16.8675 | 15.7540 | 2656 | 2692 |

Constructing both sequences took 0.0027–0.0033 ms. Compiling the reusable
bit pattern took a further 0.0212 ms on the near input and 0.0579 ms on the
reversed input. Exact Myers processed 40.6 million paired input positions
per second on the near case and 0.050 million on the reversed case. The
benchmark also prints throughput for the other methods and for size 256.

Two optimizations depend strongly on the workload. Trying a short Myers
search before Hirschberg brought the near-case readable methods below
0.08 ms from about 9.3 ms. Stopping Ukkonen at its first exhausted row cut
the reversed-case comparison from 0.272 ms to 0.0045 ms. Tracking that row
cost about 0.02 ms on the near input. Packed alignment traceback brought
peak RSS at this size from about 20 MiB to 2.6 MiB, with extra time for
packing and replay.

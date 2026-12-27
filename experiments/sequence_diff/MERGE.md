# Can two clean merges disagree?

Yes. The [spark-merge example](../../apps/spark_diff/README.md#does-another-shortest-alignment-change-the-result)
has two equally short ways to align the one surviving increment. In one
merge it executes before a doubling and in the other it executes afterwards.

For fixed base, left and right byte strings, vary **only** the choice of
longest common subsequence alignment between base and each side. Use the
same line terminators, gap cuts, equality tests and whole-file shortcuts
as the ordinary merge. Count alignment pairs once each. Reordering the
inserts and deletes between successive keeps does not affect the cuts.

We ask whether any merge is clean, whether any conflicts, and whether
two clean outputs differ byte for byte. We do not distinguish different
renderings of conflicts. A unique clean answer says nothing about
whether the changes make sense together.

## Reconstructing the choices

[Merge_Analysis.Build](../../apps/spark_diff/cli/merge_analysis.adb) reads
the same dense or banded correspondence rows as `spark-diff --all-lines`.
On each side the vertices are all possible keeps (i, j). Taking a separate
choice from each row would allow impossible combinations. Instead require
both coordinates to increase strictly along a chain.

The maximum chain length K is (base length + side length − distance) / 2
in lines. Every optimal alignment contributes K flagged keeps. Every chain
of K flagged keeps is an alignment of equal lines with optimal cost.

Rank a vertex by the length of the longest chain ending there. In any
maximum chain the vertex at position k has rank k. A longer prefix could
be spliced onto the same suffix, exceeding K. We compute ranks by scanning
rows in increasing order and columns within a row in decreasing order.
The latter prevents a second keep in the same row from extending the first.
For each rank store the smallest final column so far and binary search
for the first rank ending at or beyond the current column.

Add start and end sentinels. At each vertex scan the next rank and choose
any strictly increasing successor. This gives all optimal alignments and
no others. No edges need to be materialized.

## Walking both graphs

At base gap G a state records one cursor per side and the byte offsets
at the last joint cut. A cursor at row G chooses its next keep. A cursor
beyond G is already committed to that keep. In the latter case the edit's
opening cut has passed. Its closing cut depends only on the pending keep,
so we can forget the preceding one.

Evaluate [Gap_Value](../../apps/spark_diff/src/merge_cuts.ads) before and
after the gap. At each jointly enabled cut use
[Decision](../../apps/spark_diff/src/text_merges.ads) on the three slices
since the previous joint cut. An insertion immediately beside a deleted
line can therefore survive. A replacement of that line may conflict.

At the next gap, paths with identical state have exactly the same future
choices. Retain the following information per state.

* One witness of a conflict, if present. Conflicts persist. If all paths
  here have conflicted, their previous cut no longer affects the answer.
* Up to two witnesses with **distinct clean byte prefixes**. Every clean
  continuation appends the same suffix to both, so they remain distinct.
  If a continuation conflicts, both conflict. Keeping any third prefix
  could never change the classification.
* The number of incoming paths, independently of discarded witnesses.
  This counter saturates at 2⁶³−1. No decision uses the count's magnitude.

Back links record matched pairs. Clean output is a linked sequence of
slices of the two inputs. Equality compares exact bytes backwards until
a shared prefix, even across different slice boundaries. Replaying a
merged witness builds the complete cut maps and runs the ordinary
`Join` and `Merge_Path`. It checks the conflict bit and every clean output
byte against the search. Patch witnesses go through `From_Matches`, a
replay and cost check and the checked unified renderer.

After the two correspondence tables, ranking V vertices costs O(V log(V+1))
time. With C successor candidates scanned, T joint transitions, peak
frontier F and B bytes inspected in slice and prefix comparisons, the
sweep takes O(C + T log(F+1) + B) time. The maps store two layers. Back
links and slices cost O(T) in total. F is bounded by the product of the
vertex counts and the possible triples of cut coordinates. This is a
polynomial bound with a large worst case. The CLI caps the work and
returns an error on exhaustion.

## Testing a proposed result

The ordinary merge can establish membership directly. For a different
result, carry a byte offset in the state and compare both emitted fragments
against the candidate there. The candidate fixes whether a newline must
precede a conflict marker. Retain one path per conflict status at each
matching offset. Discard a path on its first difference, including EOF.
For identical coordinates and offsets the future choices and the remaining
target bytes are identical. Every partial alignment can be completed, so
the largest number of matching bytes seen on any branch is the longest
attainable prefix. This includes branches which match only part of the
last fragment. [Common](../../apps/spark_diff/src/merge_prefixes.ads)
proves this comparison for an individual fragment.

## Independent regions

A keep is forced if it is the only vertex at its rank. Every longest
chain passes through that rank, and every vertex belongs to some longest
chain. A base line with a forced keep on each side therefore fixes all
three coordinates. Both cuts immediately around that line are enabled,
so the line itself passes through unchanged. Any prefix and suffix at
those same two vertices can be spliced together. This gives independent
choices even if adjacent regions have very different alignment counts.

`--regions` finalizes the summary just before each such line and starts
again just after it, forgetting earlier conflicts. The final sentinels
close the last region. A witness omits the boundary keeps and rebases
the remaining coordinates to the slice. The oracle independently
intersects the actual keep pairs of all longest alignments. It compares
all reported spans and labels, including insertions with an empty base.

## Evidence and limitations

[Merge.lean](lean/Merge.lean) proves the rank argument for a transitive
order and the summary laws. [MergeSearch.lean](lean/MergeSearch.lean)
implements a layered search. Its `classify` theorem proves the three
answers equivalent to quantifying over all legal paths from the origin.
`explain_iff` proves exact result membership with prefix pruning.
`witness` and `explanation_witness` together with `exhaustive` establish
that every retained trace is a legal path. See the [manual mapping](lean/README.md#merge-search).

[Merge_Witnesses.Replay](../../apps/spark_diff/src/merge_witnesses.ads)
checks both reconstructed alignments before the CLI prints a search
witness or patch. SPARK proves acceptance exactly for strictly ordered
equal-line matches with the supplied costs, and proves the returned
bytes and conflict bit satisfy the resulting merge plan. The costs come
from the correspondence computations or fresh pairwise alignments on
local slices. The quick positive path uses the ordinary alignments and
proved merge renderer directly.

The graph supplied to Lean is an assumption. There is no mechanized
refinement from the Ada CLI to Lean. The Ada rank computation, graph
construction, cursor and boundary handling, compressed storage, reporting
of the first impossible byte and resource limits have differential tests.
The Python ranking study is separate from both proofs.

Run from the repository root with Lean on PATH for the proof target.

```sh
make -C experiments/sequence_diff prove-lean
make -C apps/spark_diff build
(cd apps/spark_diff && MERGE_EXHAUSTIVE=1 python3 tests/test_merge.py)
```

The [independent oracle](../../apps/spark_diff/tests/test_merge.py)
enumerates all maximum alignments and groups overlapping edit intervals.
The extended run adds all 3,375 triples of binary-alphabet files of up to
three lines. A separate release case yields 2⁵⁰ alignment pairs in fewer
than 1,000 transitions.

### Historical Ada files, 2026-12-27

Across 43 two-parent merges there were 632 distinct triples of regular
Ada source blobs modified differently on both sides at the same path.
The study excluded renames, additions, deletions, merges without exactly
one merge base, and identical side blobs. Each row counts files.

| Analysis at the default limit | Default clean | Default conflict |
| --- | ---: | ---: |
| Unique | 486 | 0 |
| Ambiguous only | 11 | 0 |
| Conditional conflict only | 7 | 4 |
| Ambiguous and conditional conflict | 22 | 13 |
| Inevitable conflict | 0 | 87 |
| Unresolved | 1 | 1 |

Of the 527 clean default results, 33 admitted two different clean outputs.
For all 33 the selected witnesses differed in their non-trivia Ada tokens.
Both witnesses parsed without diagnostics in 32 cases. In GNAT Studio
merge `b80bb32c2`, one witness in `kernel/src/gps-kernel-project.adb`
calls `Load_Desktop` twice in succession. The other calls it once there,
as does the recorded merge. Both parse. The file has 32,920,473,600
alignment pairs. The analyzer visited 4,366 transitions with a peak of
98 states.

There were also seven files for which the ordinary clean result differed
from the recorded file and a witness matched it exactly. In the same
GNAT Studio merge, both parents introduce one declaration of
`Highlighting_Data_Record` in `src_editor/src/src_editor_buffer.ads`.
The ordinary merge emits two. The first clean witness and the recorded
file each have one.

That single merge accounts for 26 of the 33 cases. Excluding it leaves
7 of 259 clean default results. This is a sample of local histories,
with strong clustering. The numbers measure sensitivity to line alignment,
not the rate of bugs in Git or in merged code.

| Repository | Tip | Two-parent merges | File triples |
| --- | --- | ---: | ---: |
| GNAT Studio | `5ec02a6369` | 994 | 414 |
| GPR | `d15075f233` | 852 | 192 |
| GNATCOLL core | `96ae806114` | 249 | 25 |
| GPRbuild | `e2554e9deb` | 126 | 1 |
| SPARK2014 | `a9c89d778e` | 3,095 | 0 |

[merge_history.py](tests/merge_history.py) reads Git objects without
checking out historical trees. For example, from this directory with
`repo` set to a GNAT Studio checkout, run

```sh
python3 tests/merge_history.py "$repo" --tip 5ec02a6369 > cases.jsonl
python3 tests/merge_history.py "$repo" --measure cases.jsonl > results.jsonl
```

Add `--ada-tokens` to the measurement with Libadalang Python bindings
available. It records parse diagnostic counts and compares token kinds
and spellings after skipping trivia. It performs no semantic analysis.

### Explaining and ranking the same files, 2026-12-28

`spark-merge --explain` found a matching pair of shortest alignments for
**523 of 632** recorded files. The remaining 109 were impossible under
this policy. All 520 clean results of the Git 2.43 default three-way
file replay had witnesses. One of them, GNAT Studio's
`src_editor/src/src_contexts.ads` in `b80bb32c2`, matched neither clean
example from `--analyze`. Both patches from its explanation reproduced
the respective parents. A match establishes compatibility. Many different
alignments or a manual edit can lead to those bytes.

Region listing completed on 629 files. Their 451 reported regions
across 143 files reproduced all 629 whole-file classifications when
combined. All 831 local witness requests replayed successfully. Three
files hit the default limit. In one of them whole-file classification
already established an inevitable conflict.

For example, GNAT Studio's `completion/core/src/engine_wrappers.adb`
in the same merge reports the following single region.

```text
region 1 base 313 2 left 334 6 right 336 8 ambiguous, conditional conflict
```

Here `--region=1 --witness=clean-1` emits two consecutive guards on
`Loc.File_Path = No_File`. The second clean witness emits one guard,
as does the recorded merge.

[merge_policies.py](tests/merge_policies.py) compares the following rules.
The ordinary and strict rules can decline a merge even when a clean
alignment exists. The other four always prefer a clean alignment and
use the first encountered path to break equal scores.

* **Strict** accepts only a unique clean result with no possible conflict.
* **First** uses the first clean path in the Python search as a control.
* **Shared** maximizes bytes emitted from joint cuts at which both sides
  contain exactly the same change from the base.
* **Context** maximizes adjacent real keeps that are consecutive on both
  axes, summing across the two alignments.
* **Syntax** minimizes cuts through Ada statements and declarations.
  At each nonempty edit, charge the Libadalang nesting depth across
  both endpoints in both files. An insertion charges its base gap twice.
  An input with parse diagnostics stops the experiment.

For multiple clean outputs the script reconstructs both graphs from
`spark-diff --all-lines`. At each joint state a better prefix for a given
score can replace a worse one because all future increments are identical
for a fixed continuation. Every distinct selected result is checked with
`--explain`. This searches beyond the two example witnesses.

| Rule | Clean | Declined | Unresolved | Exact recorded matches | Files with excess lines |
| --- | ---: | ---: | ---: | ---: | ---: |
| Ordinary | 527 | 105 | 0 | 509 | 17 |
| Strict | 486 | 144 | 2 | 481 | 7 |
| First | 543 | 87 | 2 | 520 | 21 |
| Shared | 543 | 87 | 2 | 522 | 19 |
| Context | 543 | 87 | 2 | 519 | 22 |
| Syntax | 543 | 87 | 2 | 519 | 22 |

The last column flags a clean output if a nonblank, non-comment line
occurs more often than in **any** input, after stripping surrounding
whitespace. All flagged lines here increased in both parents relative
to the base. This proxy counts ordinary repeated Ada delimiters too.
Recorded files themselves show excess lines in 30 cases. Agreement with
history and line counts both require human interpretation.

On the **526** files accepted by both ordinary and shared, shared raised
exact agreement from 508 to 516 and reduced files with excess lines
from 17 to 10. Taking the 17 additional clean merges matched only six
recorded files and added nine files with excess lines. Across the 46
ambiguous files, shared changed four results compared with first. It
gained two exact matches, `engine_wrappers.adb` and `src_contexts.ads`,
both in the same GNAT Studio merge. Context and syntax picked identical
outputs throughout. The evidence favors showing alternatives for review.
It gives little reason to resolve a conflict automatically.

Median elapsed times in one local run were 14 ms for the ordinary CLI
and 18 ms for classification, including process startup. Ranking all
four scores together on the 46 ambiguous inputs took an additional
median 1.91 s, including both correspondence queries and Ada parsing,
excluding the final explanation checks. These timings include concurrent
test workloads. The prototype is offline research.

Run from this directory with the two CLI tools built and Libadalang
available to Python for the historical run. The small test compares the
best scores and tied outputs against every complete path pair without
prefix pruning. It uses synthetic boundary costs.

```sh
python3 tests/test_merge_policies.py
python3 tests/merge_policies.py "$repo" < cases.jsonl > policies.jsonl
```

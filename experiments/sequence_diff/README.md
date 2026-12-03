# Generic sequence comparison in SPARK

Instantiate `Sequence_Diffs` with a definite element type and an element value
for initializing spare script slots. Matching uses Ada equality. No ordering,
hash, or numeric encoding is required. The character proof instance and the
natural line-ID instance in [spark_diff](../../apps/spark_diff/) both exercise
the same generic body.

`Diff` is budgeted Myers. It writes a complete script into a caller-owned
buffer and returns the used length. `Apply` reconstructs the target.
`Minimal` certifies shortestness against every valid competitor. The
[certificate argument](../../apps/spark_diff/docs/minimality.md) describes
the bounded search and fallback.

Run `make build`, `make test`, and `make prove` from this directory. The proof
target analyzes the concrete character instance with arbitrary sequence values
and lengths satisfying the API preconditions.

`Sequence_Diffs.Distances` accepts slices with arbitrary positive lower
bounds. `Reference` computes the edit-graph recurrence for unit-cost
Levenshtein or insertion/deletion distance. `Ukkonen` returns the exact
Levenshtein distance through the given threshold and returns threshold + 1
above it. The lower bound from the difference in prefix lengths allows the
banded implementation to discard all other diagonals. It updates one band in
place, with at most `2 * Limit + 1` cells. A length difference above the
threshold returns before allocating the band. See [Ukkonen's paper](https://www.cs.helsinki.fi/u/ukkonen/InfCont85.PDF).

Run `make differential PYTHON=/path/to/python` with RapidFuzz installed to
compare against its Indel and Levenshtein implementations.

`Distances.Subsequences.Hirschberg` returns the pairs of one-based offsets
forming a longest common subsequence. Each recursive call bisects the source.
A rolling row of costs carries the column where the chosen optimal path
crossed the middle row. Reconstruction releases that row before recursing on
the two rectangles. Its working storage is linear in the target length plus
the logarithmic recursion stack. The postcondition checks both inputs at each
returned pair. `Lemma_Length_Bound` applies to an arbitrary common subsequence
and proves that its length cannot exceed the returned length.

`Alignments.Align` implements Needleman–Wunsch and Smith–Waterman with
configurable match and mismatch scores and a nonnegative linear gap penalty.
It returns the score, both endpoints and the forward move sequence in the
used suffix of the output buffer. The `Follows` predicate replays every move,
including its weight. The global result maximizes score between the two full
input endpoints. The local result attains the maximum over all grid endpoints
and permits an empty alignment. The production implementation retains one
score row and a two-bit predecessor per cell for traceback.

`make differential` also needs Biopython for the alignment score oracle.
`make bench` runs native comparisons on Linux, reports input construction
and comparison time separately and reads each process's peak resident memory.

`Distances.Shortest_Scripts.Myers` always produces a shortest insertion/deletion
script. At depth D, its rolling frontier records the greatest number of keeps H
after P deletions and Q insertions, where P + Q = D. A path then ends at
(P + H, Q + H). Matching runs extend the better predecessor. When both input
ends are covered, a second pass saves just the predecessor rectangle needed
for traceback. A ghost longest common subsequence witnesses that the search
must arrive by the optimum depth. The traceback supplies actual increasing
matches and the script's cost equals the independent grid optimum. Hirschberg
runs only in the proof of this search bound. For input lengths N and M,
the rolling frontier and output use O(N + M) space, while the traceback
rectangle uses (P + 1)(Q + 1) entries.

`Distances.Bit_Vectors.Compile` prepares a reusable pattern, grouping equal
elements within each 64-position block. `Distance` propagates horizontal
score changes across blocks, including a partially occupied final word.
The proof connects each bit of both output difference vectors to the scalar
Levenshtein recurrence. The block dictionaries use equality and support
arbitrary alphabets. Each dictionary lookup compares at most 64 keys.

# Lean bridge for line correspondence

Every complete edit path consumes source element X once, either by deleting
it or by keeping it at an equal target element. Fix that step. The cheapest
path through it combines the cheapest prefix, the step and the cheapest
suffix. Minimizing over these steps recovers the global distance. Ties
are exactly the set of possible correspondences.

## Proof boundary

GNATprove checks the [Ada implementation](../src/sequence_diffs-distances-correspondence.adb)
against its [postconditions](../src/sequence_diffs-distances-correspondence.ads).
For `Analyze` it proves that the distance is an attained minimum over
eligible steps. For `Analyze_All` it proves that the distance equals the
full prefix optimum and that the packed score changes reconstruct the
required prefix costs. The two flag values describe all ties exactly.
GNATprove also checks the classification of nonempty rows, arithmetic,
indexing and termination.

[Correspondence.lean](Correspondence.lean) proves the interpretation of
those contracts for arbitrary input sizes. The table gives the manual
mapping. The [grid experiment](#translating-the-edit-grid) checks the
central recurrences and flags using a translation of SPARK. GNATprove
receives no assumed theorem.

| SPARK | Lean |
| --- | --- |
| `A'Length`, `B'Length`, `X` | `m`, `n`, `x` with `0 < x ≤ m` |
| Equality of elements at one-based offsets | `eq i j`. Outside the input rectangle its value is arbitrary. |
| `Describes`, `Edit_Cost` | `Path eq 0 0 m n c` consumes both sequences. Each keep advances both coordinates at cost zero. Delete and insert advance one coordinate at cost one. Values on edits are determined by the inputs. |
| [Optimum](../src/sequence_diffs-distances.ads) with `Insert_Delete` | `Prefix` on consumed counts. The recurrence extends beyond the rectangle without affecting cells inside. |
| `Remaining` | `Suffix` on the same coordinates, starting at the far corner. |
| `Eligible`, `Through` | The same names. Column J counts target elements **after** the step, so the previous column is J for deletion and J−1 for a keep. |
| `Analyze` | `Minimum.lower` comes from the inequalities for every eligible step. A set flag and the corresponding equality give `Minimum.attained`. Each flag is the left side of `exact_crossing`. |
| [Bands.Analyze_Band](../src/sequence_diffs-distances-correspondence-bands.ads), `Get` | `Via.in_band` places the column after the edit in the interval X − deletions through X + insertions. The probe gives `total` and `balance`. |
| `Analyze_All`, `Exact` | Each flag compares the cost through one eligible edge to the full prefix optimum, the left side of `global_crossing`. |
| [History.Steps.Advance](../src/sequence_diffs-distances-correspondence-history.ads) | `Active` is a predicate on child positions, false outside 1 .. m. `Parents` maps to `parents` and `Introduced` to `introduced` on a layer with the same dimensions and flags. |

`Prefix` and `Suffix` each have lower-bound and attainment proofs.
A mismatch diagonal of cost two expands to a deletion and an insertion.
`Path.cross` splits any complete path at X. Conversely, `Via.path`
concatenates a prefix, the specified edit and a suffix. The theorem
`distance` identifies the cut minimum with the full prefix optimum.
`global_crossing` proves each flag equivalent to existence of a shortest
path through that edit. `exact_crossing` applies the result to one cut.
`row_nonempty` establishes that every source row in the full table has
at least one flag set. This last fact is available in Lean only. A SPARK
caller of `Classify` can check the row for a set flag after `Read_Row`.

`Path.imbalance` bounds the length difference of a path by its cost.
Applying the bound on both sides of the crossing proves `Via.in_band`.
The SPARK proof independently uses the length bounds on `Optimum` and
`Remaining` to exclude all outside columns. Inside the band,
`Lemma_Step` justifies discarding a score when its cost plus the opposite
length difference exceeds the budget. The band postcondition covers
every column, including those omitted from storage.

## Translating the edit grid

Run `make test-grid LEAN_PYTHON=python3` from `experiments/sequence_diff`
with Libadalang available to that interpreter, SPARKlib visible to the
project tools and Lean on PATH. `make prove-grid` checks just the proofs.
Run `make prove` separately for the implementation. The library and
`make test-bridge` remain independent of the translator.

The [total model](edit_grid.ads) uses one Boolean per pair of input
elements. Row `i`, column `j` records whether the elements at those
one-based offsets compare equal. The separate column count preserves the
target length for an empty source. For example, comparing `aa` to `a`
gives two rows of one true bit each. The distance is one. The first
source element can be deleted at column zero or kept at column one.
Both flags must survive.

* The [generic adapter](grid_bridge.ads) constructs this grid in static
  ghost code, using the actual equality of the instance. The quadratic
  table never enters the running algorithm. GNATprove checks the
  [character instance](character_grid.ads), including arbitrary array
  origins, for every input allowed by the original contracts. Two
  inductions establish equality with `Optimum` under `Insert_Delete`
  and with `Remaining`. The other lemmas relate `Eligible`, `Through`
  and both fields of `Exact` at every valid cell.
* [spark_to_lean](../../../experiments/spark_to_lean/README.md) starts at
  `Edit_Grid.Flag` and emits `obj/lean/Grid.lean`. Its dependencies are
  total on arbitrary grids. Missing comparisons are false. The prefix
  recurrence extends to all natural coordinates, as required by `Prefix`.
  The suffix recurrence stops at or beyond either boundary. Its measure
  is the remaining sum of the two coordinates' distances to the far
  corner, clamped at zero.
* [GridProof.lean](GridProof.lean) instantiates the existing `Prefix`,
  `Suffix` and `History.Layer` definitions with the translated functions.
  `flag_witness` characterizes each flag at the global optimum by a shortest
  path witness. `cut` derives the same result when a distance is a lower
  bound on all eligible crossings and is attained by a flagged crossing.
  These are the two facts supplied by the single-row contract.

The proof relies on the translator preserving the SPARK expressions.
The quantified procedure postconditions still require the mapping above.
The experiment covers insertion/deletion correspondence. Levenshtein,
script construction, band storage, history updates and merge search stay
outside the export.

## Linear histories

[History.lean](History.lean) represents each child-to-parent comparison
by a `Layer`. Its `flag` is the dense or banded crossing contract.
`Layer.exact` uses `global_crossing` to recover a shortest script
witness for each edge. Deletion at any gap can end a lineage here.
A keep continues at the corresponding parent position.

`compose` proves by induction that iterating the two set operations
reports exactly the answers reachable by following individual witnesses.
`single` specializes this to one starting line. Answers include origins
at zero-based depths and positions still pending after the last layer.
Distinct alternatives can use different shortest scripts at the same
depth. The caller supplies consistent adjacent snapshots, exact maps
and matching set bounds. Git traversal and the driver's bookkeeping
are outside both proofs.

## Replay

Run `make test-bridge` from `experiments/sequence_diff` with Lean on PATH
or set `LEAN` to its executable. Tested with Lean 4.37.1 using only the
standard distribution. `make prove-lean` checks the theorems and prints
their axiom dependencies.

The [Ada test](../tests/test_correspondence.adb) enumerates every legal
script on binary words through length four. It checks the Myers probe at the optimum and just below it, compares
every band cell with the full table, then compares every table row
and the global distance against the single queries, checks both flags
and the classification against enumeration, and emits the table rows.
[Replay](Replay.lean) computes the global optimum and the two flags using
the executable grids proved to satisfy `Prefix` and `Suffix`.
The build compares both traces byte for byte on 3,038 single-row
queries and 1,275 sets covering every subset of source positions on
binary words through length three. The Ada test also checks that dense
and banded history steps agree. This finite test checks the manual
mapping independently of the proof. `make test-grid` also runs
[GridReplay](GridReplay.lean) with the translated optimum and flags.
Both Lean computations use the same [trace format](Trace.lean) and
are checked separately against Ada.

## Merge search

[Merge.lean](Merge.lean) and [MergeSearch.lean](MergeSearch.lean) use the
same notion of a legal layered graph as the [merge study](../MERGE.md).
The mapping to [Merge_Analysis](../../../apps/spark_diff/cli/merge_analysis.adb)
is manual.

* A vertex number names a state within one layer. Layer zero starts at
  vertex zero. One `Advance` through a base gap produces the next layer.
  Lean lists incoming edges, while Ada discovers them from their sources.
* Each `Extend` yields the fragments at the joint cuts. In classification,
  `none` denotes an absorbing conflict and `some` holds clean bytes.
  `reduce` corresponds to retaining a conflict and up to two distinct
  clean prefixes in `Collect`. Traversal order may select different
  witnesses. The three classification predicates are invariant.
* For explanations, use rendered fragments including any marker bytes,
  with the start-of-line flag and conflict status distinguished by the
  vertices. Ada uses the last matched candidate byte to recover the flag
  and stores the two statuses in separate slots. Two matching prefixes
  with the same length are necessarily equal. Lean stores the actual
  prefix where Ada stores an offset.
* A route traces the edges back to the origin. Ada reconstructs its two
  lists of keep coordinates from back links. The SPARK checker validates
  the reconstructed lists and replays the selected cuts. The Lean model
  takes the edges as inputs. It does not check the Ada storage layout,
  the enumeration of edges, or the CLI's counts and limits.

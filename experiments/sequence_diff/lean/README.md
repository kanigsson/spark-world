# Lean bridge for line correspondence

Every complete edit path consumes source element X once, either by deleting
it or by keeping it at an equal target element. Fix that step. The cheapest
path through it combines the cheapest prefix, the step and the cheapest
suffix. Minimizing over these steps recovers the global distance. Ties
are exactly the set of possible correspondences.

## Proof boundary

GNATprove checks the [Ada implementation](../src/sequence_diffs-distances-correspondence.adb)
against its [postconditions](../src/sequence_diffs-distances-correspondence.ads).
It proves that the reported distance is an attained minimum over eligible
steps, that both flags at every column describe all ties exactly, and that
`Classify` summarizes these flags. It also proves the arithmetic, indexing
and termination obligations.

[Correspondence.lean](Correspondence.lean) proves the interpretation of
those contracts for arbitrary input sizes. The bridge is manual. Lean
does not parse Ada, and GNATprove receives no assumed theorem.

| SPARK | Lean |
| --- | --- |
| `A'Length`, `B'Length`, `X` | `m`, `n`, `x` with `0 < x ≤ m` |
| Equality of elements at one-based offsets | `eq i j`. Outside the input rectangle its value is arbitrary. |
| `Describes`, `Edit_Cost` | `Path eq 0 0 m n c` consumes both sequences. Each keep advances both coordinates at cost zero. Delete and insert advance one coordinate at cost one. Values on edits are determined by the inputs. |
| [Optimum](../src/sequence_diffs-distances.ads) with `Insert_Delete` | `Prefix` on consumed counts. The recurrence extends beyond the rectangle without affecting cells inside. |
| `Remaining` | `Suffix` on the same coordinates, starting at the far corner. |
| `Eligible`, `Through` | The same names. Column J counts target elements **after** the step, so the previous column is J for deletion and J−1 for a keep. |
| `Analyze` | `Minimum.lower` comes from the inequalities for every eligible step. A set flag and the corresponding equality give `Minimum.attained`. Each flag is the left side of `exact_crossing`. |

`Prefix` and `Suffix` each have lower-bound and attainment proofs.
A mismatch diagonal of cost two expands to a deletion and an insertion.
`Path.cross` splits any complete path at X. Conversely, `Via.path`
concatenates a prefix, the specified edit and a suffix. The theorem
`distance` identifies the cut minimum with the full prefix optimum.
`exact_crossing` proves each flag equivalent to existence of a shortest
path through that edit. This also covers unmatched elements, empty
targets and repeated elements.

## Replay

Run `make test-bridge` from `experiments/sequence_diff` with Lean on PATH
or set `LEAN` to its executable. Tested with Lean 4.37.1 using only the
standard distribution. `make prove-lean` checks the theorems and prints
their axiom dependencies.

The [Ada test](../tests/test_correspondence.adb) enumerates every legal
script on binary words through length four. It checks both flags, distance
and classification for each valid source offset. [Replay](Replay.lean)
computes the global optimum and the two flags using the executable grids
proved to satisfy `Prefix` and `Suffix`. The build compares both traces
byte for byte on all 3,038 queries. This finite test checks the manual
mapping independently of the proof.

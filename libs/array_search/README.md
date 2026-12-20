# Array_Search

Binary search on arrays indexed by Positive. Instantiate `Array_Search.Bounds`
with an element type, its array type, a key type and a function that
classifies one element relative to a key. The key may have a different
type from the elements.

For the selected key, the classifications must be ordered as zero or more
`Before`, then zero or more `Match`, then zero or more `After`.
The proof precondition `Ordered` states this requirement. The caller must
supply a stable comparison and establish ordering. The search uses
logarithmically many comparisons and constant auxiliary storage.

`Lower_Bound` counts elements before the key. `Upper_Bound` also counts
matches. The half-open range of matching offsets is therefore
`[Lower_Bound, Upper_Bound)`. Both counts are zero for an empty slice.
For `[2, 3, 3, 5]` and key 3 they are 1 and 3. Add an offset to
`Data'First` only when it is strictly less than `Data'Length`.

See the [integer instance](tests/search_examples.ads) and the
[interval lookup](../../libs/tui/src/tui-width.adb) in the terminal library.
Run `make test prove` with the [pinned FSF tools](../../tools/toolchain.mk).
The tests compare both counts with a linear scan, including duplicate keys
and slices ending at Positive'Last. GNATprove proves both partitions and
termination through the integer instance. The TUI proof also checks that
its interval ordering satisfies the precondition.

## Sequential sorting

Instantiate [Array_Search.Sorting](src/array_search-sorting.ads) with
an element type, a Positive-indexed array type and a comparison returning
`Before`, `Match` or `After`. Supply a total preorder and ordinary value
equality. For arrays of elements searched by another element, the same
comparison works for both sorting and bounds.

`Sort` uses in-place selection sort for small arrays. It needs constant
runtime workspace, at most one exchange per position and quadratic
comparisons. Equal keys can change their relative order. The postcondition
orders every pair of positions and preserves every original element's
multiplicity, including records with matching keys and distinct payloads.
The snapshots and occurrence counts are proof-only.

GNATprove checks generic bodies through actual instances. The
[examples](tests/search_examples.ads) cover integers in increasing order
and records in decreasing key order. Reprove each new instance with its
own comparator.

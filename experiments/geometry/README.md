# Geometry

Exact planar geometry for integer grid points. Coordinates span the entire
signed 32-bit range. All geometric computations use integers.

The root package exposes signed twice-area, orientation, squared distance,
distance comparison and the oriented in-circle determinant. The latter is
positive inside a counterclockwise circle, zero for cocircular points, and
changes sign when the defining triangle is reversed. Four collinear points
also yield zero. Use `Value` to convert the raw determinant to an unbounded
integer and `Sign_Of` to classify it.

The kernel uses native signed 128-bit intermediates. The degree-four
determinant uses two 128-bit fields and a radix of 2^60. The split gives
each signed partial product room to accumulate before one normalization.
For a sign query, factors with absolute value at most 2^61 use a single
native sum. Wider factors use the split product. Both paths prove against the
same unbounded-integer model.

Run `make build`, `make test`, `make test-contracts`, and `make prove` here.

`Geometry.Polygons` provides closed-segment intersection, even-odd ring
membership with an explicit boundary result, and signed shoelace area.
Rings close implicitly. Empty rings have zero area and contain no points.
Repeated vertices, self-intersections, and either winding order are accepted.
The differential tests compare these queries with GEOS through Shapely.

`Geometry.Pairs.Closest` returns two distinct original indices attaining the
global minimum squared distance. Any minimizing pair is admissible. Equal
coordinates at different indices have distance zero. Two input elements are
required. Arbitrary positive lower bounds are supported.

The production search radix-sorts interleaved coordinate bits, then builds a
balanced tree of bounding rectangles in that order. A subtree can be skipped
once its minimum possible squared distance is at least the incumbent. The
reference scans all ordered pairs. The tree uses linear scratch space and
logarithmic search depth. Adversarial boxes can still give quadratic work.

`make differential` uses Shapely, SymPy and SciPy. `make bench` reports the
median of five Linux release processes, with a monotonic timer around the
operation and peak RSS from the process. On the development x86-64 host,
4,000 deterministic 20-bit points took 0.83 ms for construction, 3.99 ms
for the whole search and 114.95 ms for the exhaustive scan. Peak RSS was
2,404 KiB for the tree search. At 32,768 points the whole search took
47.83 ms with 4,396 KiB peak RSS. The in-circle sign ran at 46.8 million
queries/s on the 20-bit grid against 10.9 million/s for constructing the
split determinant. On the full-width grid these rates were 9.2 and 9.8
million/s. Input generation and result printing are outside the timer.

`Geometry.Hulls.Convex_Hull` returns a lower chain from the lexicographic
minimum to maximum and an upper chain from maximum to minimum. For a polygon,
walk both chains in that order, dropping the last vertex of each. A singleton
has one vertex in each chain. Collinear input gives its two extremes.
Each directed edge has every input point on its left or on the edge line.
A collinear tie goes to the farthest site in the direction of traversal.
These properties and endpoint and vertex provenance define the hull contract.

`Envelope` uses output-sensitive gift wrapping with O(nh) time for h
vertices. The reference tests each possible next vertex against every
remaining site. The production march needs an output buffer with n slots.
Its proof counts points below a linear projection to establish termination
and capacity. Replacing a runtime radix sort with this ghost count reduced
one 32,768-point run from 19.65 to 8.43 ms per hull, with peak RSS dropping
from 4,452 to 2,896 KiB.

`Geometry.Delaunay.Next (P)` starts an exact point-set triangulation.
While the cursor is found, consume `Face` and call `Next (P, Item.Edge)`.
Face vertices are original indices in counterclockwise order. Duplicate sites
use their first occurrence. Empty, singleton and collinear sets have no
two-dimensional faces.

For four or more sites on one empty circle, the faces form a fan from the
lexicographically smallest site. B and C must be consecutive on the arc
away from the root A. The contract requires all sites to lie outside or on
the circle, and every cocircular site to be on the left of BC or on BC.
The cursor proves that every earlier directed edge since the previous cursor
contains no canonical face. Its row and column mapping has a proved inverse.

The streaming routine visits directed edges in input order. An in-circle
comparison eliminates one of two competing anchors for a given edge. Two
sites inside the diameter disk on opposite sides rule out the entire edge.
Nearest sites in adjacent octants supply inexpensive early witnesses.
The scan uses constant working space and O(n³) worst-case time over a mesh.
`Reference_Opposite` enumerates every anchor against every site, giving an
O(n⁴) reference mesh. The external tests compare unique triangulations with
SciPy/Qhull, and check GEOS union and pairwise interior disjointness even
when multiple diagonals are legal.

`Geometry.Intersections.Intersection` returns `Disjoint`, `Single_Point`,
or `Overlap`. A single point has two signed numerators and a common positive
denominator. The fraction need not be reduced. An overlap's endpoints are
input grid points in increasing lexicographic order.

`Geometry.Delaunay.Triangulate` materializes the cursor's complete face
sequence. Its postcondition requires a legal face at every position, strict
advance, and an empty interval at every gap and after the last face. The
collector grows output chunks geometrically. For each pivot it removes sites
whose connecting edge has a strict diameter-disk witness on each side.
It searches the retained sites in original order and checks each candidate
against the full input. The proof shows that every global face survives the
reduction, including the first-occurrence rule for duplicate sites. The bulk
routine uses linear scratch space plus its output and still takes O(n³) in
the worst case. `Reference_Triangulate` produces the same ordered mesh by
exhaustive face testing.

```ada
declare
   Sites : constant Geometry.Point_Array :=
     [(0, 0), (4, 0), (0, 4), (1, 1)];
   Faces : constant Geometry.Delaunay.Triangle_Array :=
     Geometry.Delaunay.Triangulate (Sites);
   Pair : constant Geometry.Pairs.Index_Pair :=
     Geometry.Pairs.Closest (Sites);
begin
   pragma Assert (Faces'Length = 3);
   pragma Assert (Geometry.Pairs.Separation (Sites, Pair) = 2);
end;
```

`make test-contracts` runs assertion-enabled witnesses for wrong answers and
tie cases. It also checks 10,912 proposed hull chains directly against the
contract, using an independently implemented monotone-chain oracle.
`make bench-oracles` times Qhull and cKDTree on the same input sequence.

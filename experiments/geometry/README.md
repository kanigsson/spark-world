# Geometry

Exact planar geometry for integer grid points. Coordinates span the entire
signed 32-bit range. All geometric computations use integers.

The root package exposes signed twice-area, orientation, squared distance,
distance comparison and the oriented in-circle determinant. The latter is
positive inside a counterclockwise circle, zero for cocircular points, and
changes sign when the defining triangle is reversed. Four collinear points
also yield zero. The raw determinant can be converted to an unbounded integer with `Value`
or classified with `Sign_Of`.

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
Run `make differential` with Shapely installed to compare with GEOS.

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

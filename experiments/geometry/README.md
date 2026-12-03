# Geometry

Exact planar geometry for integer grid points. Coordinates span the entire
signed 32-bit range. All geometric computations use integers.

The root package exposes signed twice-area, orientation, squared distance,
distance comparison and the oriented in-circle determinant. The latter is
positive inside a counterclockwise circle, zero for cocircular points, and
changes sign when the defining triangle is reversed. Four collinear points
also yield zero. The raw determinant has a ghost integer value and an
executable sign query.

The kernel uses native signed 128-bit intermediates. The degree-four
determinant uses two 128-bit fields and a radix of 2^60. The split gives
each signed partial product room to accumulate before one normalization.
The mathematical contracts use Ada's unbounded integers.

Run `make build`, `make test`, `make test-contracts`, and `make prove` here.

`Geometry.Polygons` provides closed-segment intersection, even-odd ring
membership with an explicit boundary result, and signed shoelace area.
Rings close implicitly. Empty rings have zero area and contain no points.
Repeated vertices, self-intersections, and either winding order are accepted.
Run `make differential` with Shapely installed to compare with GEOS.

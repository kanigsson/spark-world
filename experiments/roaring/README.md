# Roaring bitmaps in SPARK

A value-semantic set of unsigned 32-bit integers. A bitmap starts empty,
grows on demand, and releases its storage on scope exit. Assignment copies
the set. The library takes and returns byte arrays and performs no I/O.

```ada
with Roaring; use Roaring;
with Roaring.Portable; use Roaring.Portable;

procedure Example is
   A, B : Bitmap;
   OK   : Boolean;
begin
   Set (A, 65_536);
   Set (A, Value'Last);
   Set (A, 65_536, Present => False);
   Decode (Encode (A), B, OK);
   pragma Assert (OK and then Contains (B, Value'Last));
end Example;
```

`Combine` implements union, intersection, difference and symmetric
difference. `Cardinality` ranges through 2**32 inclusive. `Model` exposes
a ghost SPARKlib functional set for client proofs. The executable algorithms
in `Roaring.Reference` implement the same point and set operations directly
on functional sets.

## Representation and wire format

The in-memory directory is an ordered map from the upper 24 bits of a value
to a packed block of 256 membership bits. Point lookup and updates cost
O(log b) for b occupied blocks. Algebra skips gaps and combines whole
blocks. This representation spends a tree node and 32 bytes of bit storage
even on an isolated value. Widely scattered singletons are its expensive case.

The wire codec regroups blocks by their upper 16 bits. The writer emits the
no-run cookie, an offset table, and either sorted 16-bit members (through
4,096 members) or an 8,192-byte bitset. The reader also accepts the run
cookie, optional offsets, and run containers including long run lists.
`Decode` requires exactly one complete bitmap in the supplied slice.
It returns success only after validating container order, offsets, payload
bounds, cardinalities, and ordering within arrays and runs. A failed decode
preserves the destination. The supported interoperability target is the
standard 32-bit portable format. The separate 64-bit format, native memory
images, C ABI, and SIMD dispatch are outside this experiment.
[Portable format specification](https://github.com/RoaringBitmap/RoaringFormatSpec/)

## Reproducing the checks

Select matching GNAT FSF 16, GPRbuild and GNATprove tools. Put the prover
installation's `lib/gnat` on `GPR_PROJECT_PATH` for the build. The library
imports its `sparklib.gpr`. Run these commands in this directory.

```sh
make test
make flow
make prove
make format-check
```

`make test` checks point updates against functional sets, checks all four
binary operations, and reads both upstream Java fixtures. It checks the
expected membership of every value through 800,000 as well as total
cardinality. The fixtures and their license in `tests/data` are from
[RoaringFormatSpec at e7b5d62](https://github.com/RoaringBitmap/RoaringFormatSpec/tree/e7b5d62c8c0535b469a5831b392c3d8bc7c7dfba/testdata).

For the differential suite, pass a compiled CRoaring shared library.
The Python driver uses ctypes and a fixed random seed. CRoaring writes one
input, the SPARK program decodes, optionally combines and re-encodes it,
and CRoaring reads the result and tests set equality. Cases include all
65,536 high keys, the maximum value, both sides of the array threshold,
three and four run-marked containers, and 32,768 singleton runs.

```sh
make differential CROARING=/path/to/libroaring.so
```

On Linux, `make bench` measures construction and codec throughput for
200,000 consecutive insertions and for a stride of 997. It reads resident
memory after construction and peak resident memory with the decoded copy
alive. To include a native CRoaring comparison, use the same shared
library and its matching headers.

```sh
gcc -O3 -I/path/to/CRoaring/include tests/benchmark.c /path/to/libroaring.so -o /tmp/roaring-c-bench
python3 tests/measure.py --reference /tmp/roaring-c-bench
```

## What the contracts establish

The public API has no caller-supplied capacity, sorted-input precondition, or
membership precondition for point updates. Updating one member preserves every
other member. Each binary operation specifies the membership of its result
for every 32-bit value. Cardinality equals the length of the functional set.

The codec's reference predicates cover both cookies, the optional offset
table, sorted keys, the array threshold, bit order, run endpoints and
cardinality. Encoding must produce valid bytes and preserve membership.
Decoding must accept exactly a valid input, replace the entire destination
on success, and preserve it on rejection. A separate proof client imports
only the public API and proves successful round-trip into an arbitrary
destination. The native and cross-library tests also check membership against
independently constructed values in each direction.

GNATprove checks the experiment's source against the contracts shipped with
SPARKlib. Storage allocation, the compiler and the runtime are part of the
trusted environment. The test drivers and the CRoaring oracle are outside the
library proof.

## Verification and measurements

GNATprove FSF 16.1.0 discharged all 1,275 library checks, including 412
run-time checks and 453 functional contracts. The public round-trip client
brought the aggregate to 1,278. The report lists zero justified and zero
unproved checks. Flow analysis emits one warning about the temporary bitmap
whose contents have just been moved into the destination.

The following medians are from seven fresh processes on an AMD Ryzen 9
3950X, x86-64 Linux, using the optimized Ada project and CRoaring's
amalgamation compiled with GCC at `-O3`. Both programs insert 200,000 values
one at a time, retain the source while decoding, and produce the same number
of wire bytes. Encoding and decoding rates use decimal MB of wire data.
RSS is total process memory in KiB. The C benchmark uses CRoaring's default
construction without an explicit run-optimization pass.
[CRoaring revision 9c763c5](https://github.com/RoaringBitmap/CRoaring/commit/9c763c506a896fb7d3e30827d93e577b3f64a70e)

| Implementation | Stride | Build ms | Lookup Mvalues/s | Encode MB/s | Decode MB/s | RSS after build | Peak RSS through decode |
|---|---:|---:|---:|---:|---:|---:|---:|
| SPARK | 1 | 7.63 | 26.07 | 40.36 | 47.55 | 2,352 | 3,016 |
| CRoaring | 1 | 2.34 | 223.37 | 1,254.49 | 1,411.24 | 1,960 | 2,208 |
| SPARK | 997 | 75.15 | 5.24 | 5.53 | 5.45 | 29,024 | 56,796 |
| CRoaring | 997 | 3.56 | 35.42 | 2,119.50 | 1,296.43 | 2,692 | 3,832 |

Each set operation allocates a result from two equally sized sets with 50%
overlap. Times are milliseconds. The harness verifies the cardinality of
each result outside the timed interval.

| Implementation | Stride | Union | Intersection | Difference | Symmetric difference |
|---|---:|---:|---:|---:|---:|
| SPARK | 1 | 0.453 | 0.132 | 0.162 | 0.231 |
| CRoaring | 1 | 0.031 | 0.005 | 0.006 | 0.012 |
| SPARK | 997 | 138.584 | 56.329 | 51.219 | 83.741 |
| CRoaring | 997 | 0.836 | 0.155 | 0.175 | 0.312 |

Two changes followed the measurements. Borrowing an existing packed block
for a point update cut consecutive construction from 28.2 to 8.6 ms in
the first comparison. Replacing repeated tree searches with ordered cursors
cut sparse union from 317 to 141 ms and raised sparse encoding from 2.3 to
5.4 MB/s in a three-sample comparison. At stride 997 each inserted value
requires its own tree node. The 200,000-node directory and the work of
converting between packed blocks and portable containers remain significant
costs. The benchmark's two distributions do not characterize other workloads.

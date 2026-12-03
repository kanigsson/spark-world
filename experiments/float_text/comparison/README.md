# Cox unrounded scaling and Żmij comparison

This optional driver builds the SPARK Cox implementation alongside the original
codec and three upstream implementations. It covers finite binary32 and
binary64 shortest formatting and decimal parsing. The companion Żmij port
only formats binary64.

The Ada prototype shares the existing 18-digit scanner, scientific rendering
policy and exact arithmetic fallback. It derives a 128-bit normalized power
table once at elaboration from the library's existing table. Cox's unrounded
value carries the integer, half and sticky bits. Formatting chooses the grid
from the ulp, with a separate scale for an asymmetric power-of-two cell. Its
inward-rounded endpoints decide whether there is a multiple of ten; otherwise
it uses the sole candidate or rounds the center. Parsing scales the retained
prefix and consults more digits when its two endpoints disagree. The prototype
uses the existing exact search in that case. The native Zig parser also has a
machine-float fast path and a specialized exact midpoint comparison.

## Scaling proof

The prototype calls `Float_Text.Scaling.Scale` for its formatting endpoints,
center and decimal prefix. Run `make prove` to verify the SPARK kernel and
`make differential` to check the compiled cache against exact powers of ten.
The enclosing Cox formatter and parser live in the SPARK library.

Write `B = 2**64` and `P = B*High - Correction`. GNATprove establishes that
the optimized kernel gives the same result as computing
`K = X*High - floor(X*Correction/B)` in 128-bit arithmetic. For shift `S`
between 0 and 63, divide `K` by `2**(65+S)`. The quotient `j` encodes as
`2*j` for residues zero and one, and `2*j+1` otherwise. The fast path
skips the correction multiply when the discarded high-word bits are nonzero.
A borrow can then reduce the high word by one without changing the retained
bits, and the wrapped low word is at least two.

The Python checker reads both limbs of every multiplier from the Ada test
executable. For decimal exponent `q`, let `r` be the exact power of ten
normalized to `[2**127, 2**128)`. It verifies `0 <= P-r < 1`. With
`D = 2**(129+S)`, the mathematically desired result is
`floor(X*r/D) + ceil(X*r/D)`. This distinguishes an exact boundary from
either adjacent open interval, including when the cached power rounds up.

The kernel's two corresponding terms are `floor((X*P+B-1)/D)` and
`floor((X*P+D-B-1)/D)`. The first bounds the exact floor from above and
the second bounds the exact ceiling from below because `0 <= X*(P-r) < B`.
Equality of the sums **for each term separately** therefore implies equality
at every operand. Euclidean reduction evaluates these sums over the complete
operand ranges for all 667 exponents. The formatter has at least 11 leading
zeros before normalization, leaving nine trailing zeros even on its narrower
quarter-ulp endpoint. The parser normalizes a prefix at most `10**18`, giving
four trailing zeros, and its shift is at least `60 - fraction_bits >= 8`.
The certificate covers every shift from 0 to 63 for multiples of 512 and
from 8 to 63 for multiples of 16. GNATprove establishes these preconditions
at all four calls, including both decimal prefixes, from verified normalization.

For formatting, write `y = endpoint * 10**q`, where the binary endpoint
includes its binary exponent. The kernel returns `floor(2*y) + ceil(2*y)`.
An even code denotes an exact half-integer and an odd code lies strictly
between successive half-integers. The proved endpoint projections apply the
IEEE tie inclusions. The center code gives both the floor of twice the center
and its exactness for `Grids.Select_Coefficient`. Its postcondition requires
a closest, ties-to-even coefficient inside the coarsest nonempty grid.
The exact checker reads both grid choices from Ada for every binary exponent.
Each cell is at least one and less than ten grid units wide. A width-one cell
has an integer center. The lower endpoint is positive even for the first
subnormal. These facts exclude the formatter's defensive empty-window fallback.

For parsing, `Pack` has a proved postcondition expressed using the full scale
and the midpoint comparisons on either side of the returned encoding.
`Past_Boundary` uses four quarter-ulp units per code below a binade boundary
and eight above. It includes exact ties precisely for an even result.
The checker reads 80,040 compiled prefix grid choices, covering both widths,
all 667 decimal exponents and all 60 possible normalization counts. Exact
extrema put every prefix on the modeled binades or below half the least
subnormal for the early zero return. The rational power and geometry
certificates run in Python. The public scanner and text rendering contracts
do not yet express an end-to-end theorem over the value of a String.

## Reproduce

Use GNAT/GCC 16.1, a C++20 compiler and Zig. The measurement used Zig
0.18.0-dev.1385+f20d3fbca compiling the source files from the merged PR.
Supply the following source snapshots. The builder checks file hashes.

- Zig `lib/std/fmt` at PR head `8cd3c177014ee6a2e32ee8247c21b1ac1d4f6c49`. [Zig PR 37793](https://codeberg.org/ziglang/zig/pulls/37793)
- `third_party/zmij.zig` from tiehuis/zig-fp at `ff1c8757f22de94cc20cf69630568e46be4e596a`. [PR companion port](https://codeberg.org/tiehuis/zig-fp/src/commit/ff1c8757f22de94cc20cf69630568e46be4e596a/third_party/zmij.zig)
- vitaut/zmij at `e7cb9e19858d70da1a777df094e9677135083c63`. [Upstream C++ implementation](https://github.com/vitaut/zmij/tree/e7cb9e19858d70da1a777df094e9677135083c63)

From the float_text project directory run:

```sh
python3 comparison/build.py --zig-std /path/to/zig/lib/std/fmt \
  --zig-zmij /path/to/zig-fp/third_party/zmij.zig --zmij /path/to/zmij
python3 comparison/compare.py
python3 comparison/compare.py --bench
```

The correctness command exits nonzero on any measured discrepancy. With the
pinned sources the companion Zig port has 3,249 binary64 round-trip failures
on this corpus. For example, it formats −0.5 as `5e-1`. Both upstream C++
entry points, Zig fp, the Ada prototype and Float_Text passed their tested
domains. Output comparisons preserve the sign of zero and compare exact
decimal values before counting differences in spelling. Each emitted string
is also parsed through Float_Text. Parsing tests compare raw bits or overflow
with independent expectations.

The benchmark uses 8,192 reproducible signed finite encodings per width.
Every parser receives the same preformatted strings. It reports median and
range over seven interleaved trials of 64 corpus sweeps, pinned to one CPU on
Linux. Times include complete conversion and a checksum, with input creation
outside the timed loop. The Ada implementations return strings and the harness
copies them to the output buffer. Native Zig and C++ write into that buffer.
The two upstream C++ modes measure the scientific `to_chars` and default
`write` entry points separately. Their digit-writing paths differ.

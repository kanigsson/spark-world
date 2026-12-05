# Cox unrounded scaling and Żmij comparison

The driver compares the original SPARK cached codec (`spark`), the public
Cox codec (`cox`), portable Żmij, native Zig
and native Żmij on finite binary32 and binary64 values. The SPARK exact
reference also participates in the benchmark. Żmij provides formatting only.

`Float_Text.Unrounded` shares the 18-digit scanner, scientific renderer and
exact fallback with the original codec. Its 128-bit normalized powers are
derived at elaboration. The formatter projects the binary rounding cell onto
a decimal grid, including the asymmetric lower boundary at powers of two.
The parser scales both endpoints of a truncated prefix. When they round
differently it tests the full decimal coordinate against the nearby exact
midpoints, with the exact binary search available if the prediction misses. Native Zig fp also has a
machine-float parsing fast path and a specialized exact midpoint comparison.

## Cox proof

Run `make prove` to verify the kernel and its callers in SPARK and
`make differential` to check the compiled cache against exact powers of ten.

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
A unique candidate on the units or tens grid whose last digit is nonzero
can skip the center multiply. Both shortcuts prove the same postcondition
against the full center product.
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
certificates run in Python. The public grammar and signed-zero contracts and the remaining
nonzero text-level obligations are described in the [project README](../README.md).

## Portable Żmij

`Float_Text.Zmij.Format` implements the portable `yy` path in the upstream
C++ header. It uses the upper 128 bits of a 192-bit integer product. A
comparison of the fractional remainder with a half-ulp chooses a neighbouring
decimal multiple of ten when possible, or a candidate on the fine grid.
It handles asymmetric power-of-two cells separately and removes trailing
zeros before calling the same scientific renderer as the other SPARK formatters.

GNATprove checks termination, run-time safety, the exponent and shift bounds,
lossless significand shifting, the limb product and the signed result contract.
The independent certificate compares every compiled floor multiplier and
regular/irregular exponent choice with rational arithmetic. The shortest and
closest selection rules in the Ada port are tested against libstdc++. Upstream's
Lean theorem for regularly spaced binary64 values describes the mathematical
`yy` model. A refinement proof connecting the Ada classifier to that theorem
remains open. [Upstream portable implementation](https://github.com/vitaut/zmij/blob/e7cb9e19858d70da1a777df094e9677135083c63/zmij.h#L624) · [Upstream theorem](https://github.com/vitaut/zmij/blob/e7cb9e19858d70da1a777df094e9677135083c63/test/YY.lean#L1889)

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
python3 comparison/compare.py --exhaustive32 --jobs 16
```

The correctness command exits nonzero on any measured discrepancy. With the
pinned sources the companion Zig port has 3,249 binary64 round-trip failures
on this corpus. For example, it formats −0.5 as `5e-1`. The optimized and portable upstream C++ paths, Zig fp and the SPARK
implementations passed their tested domains. Output comparisons preserve the sign of zero and compare exact
decimal values before counting differences in spelling. Each emitted string
is also parsed through Float_Text. Parsing tests compare raw bits or overflow
with independent expectations.

The exhaustive check compares the SPARK Cox and Żmij images with the
source-width libstdc++ scientific conversion for all 2,139,095,040 nonnegative
finite binary32 encodings, including zero. It parses every such Cox image
back to its input bits. The signed corpus separately exercises negative
values and negative zero in both widths.

The benchmark uses 8,192 reproducible signed finite encodings per width.
Every parser receives the same preformatted strings. It reports the median
and range of seven interleaved trials pinned to one CPU on Linux. Each fast
method makes 64 corpus sweeps per trial. The exact reference makes one full
sweep per trial, and its checksum is checked against the fast methods after
accounting for the repetition count. Input construction is outside the timer.
The Ada APIs return strings which the harness copies into its buffer. The
native formatters write to the supplied buffer. Upstream C++ `to_chars`, its
default `write`, and a direct call to its portable `write_constexpr` use
different rendering paths. The portable path is the algorithm used by the
SPARK Żmij formatter. To include an older Cox executable in the same trials,
pass `--bench --previous-cox /path/to/previous/compare_conversions`.

## Measured performance at `d4ab3cb`

AMD Ryzen 9 3950X, x86-64 Linux, CPU 0. GNAT and G++ 16.1 used `-O2`.
The native Zig code used ReleaseFast and baseline x86-64. The entries
are median nanoseconds per conversion. All methods, including the rebuilt
earlier Cox executable, ran in the same seven interleaved trials.

| Implementation | binary32 format | binary32 parse | binary64 format | binary64 parse |
|---|---:|---:|---:|---:|
| SPARK Cox | 96.87 | 57.93 | 124.16 | 73.73 |
| Earlier Ada Cox (`3f3b230`) | 85.44 | 45.71 | 96.66 | 58.66 |
| SPARK Żmij, portable yy | 99.17 | — | 109.66 | — |
| Original SPARK cached codec | 291.81 | 87.11 | 293.74 | 101.18 |
| Native Zig fp | 28.32 | 37.47 | 31.50 | 39.34 |
| Upstream C++ Żmij, portable yy | 48.55 | — | 61.18 | — |
| Upstream C++ Żmij, scientific | 38.41 | — | 50.76 | — |
| Upstream C++ Żmij, default write | 15.69 | — | 17.72 | — |
| Companion Zig Żmij, known failures | — | — | 28.80 | — |
| SPARK exact reference | 21,646.57 | 60,652.79 | 175,347.30 | 437,010.32 |

On binary64, SPARK Cox formatting ranged from 107.14 to 135.66 ns/value and
SPARK Żmij from 107.96 to 119.53. The ranges overlap. Cox also supplies
a parser. The scientific C++ path is the closest optimized comparison in
output style, while portable C++ yy is the closest comparison in numerical
algorithm.

## Public codec and midpoint correction

The public codec and both baselines from `5c4b624` were rebuilt with FSF GNAT
16.1.0 at `-O2`. Seven interleaved trials ran one process at a time on CPU 14
of a Ryzen 9 3950X. The host load average was about 27 on 32 logical CPUs.
Values are median **thread CPU time** per conversion, with the observed range
in brackets. Wall time includes descheduling on the shared machine.

| Operation | Public codec | Previous Cox | Previous public cached codec |
|---|---:|---:|---:|
| binary32 format, ns | 156 [118–176] | 102 [96–147] | 424 [347–520] |
| binary32 parse, ns | 62 [47–74] | 64 [47–74] | 111 [87–139] |
| binary64 format, ns | 158 [128–192] | 142 [108–162] | 478 [357–528] |
| binary64 parse, ns | 83 [60–92] | 92 [62–98] | 141 [100–167] |
| binary32 midpoint parse, μs | 24.9 [17.4–26.8] | 92.4 [77.5–122.4] | 18.1 [15.3–23.3] |
| binary64 midpoint parse, μs | 53.1 [47.8–77.0] | 624.5 [540.5–725.9] | 57.6 [43.5–58.7] |

Each ordinary trial made 64 passes over the same 4,096 signed finite encodings
per width. The generator used the LCG in `tests/measure.adb`, taking the sign
from its high bit. Each parser received the same preformatted strings. Each
midpoint trial made one pass over the 4,096 inputs generated by
`midpoint_corpus` in `tests/bench.py`. Corpus construction and input were
outside the timer. Checksums agreed across implementations. The older cached
parser compared a single exact boundary given adjacent endpoint predictions.
The public codec verifies the other boundary of the selected cell as well.

## Round-trip proof changes

Seven paired trials compared the implementation at
`342bf9a` with the unified codec at
`0da9924`. Each trial ran one process at a time on CPU 17, interleaving both
versions over the same 4,096 signed inputs and 96 passes per operation. The
host's one-minute load average was 4.7 on 32 logical CPUs. Checksums agreed.
Times are median thread CPU nanoseconds per conversion with the trial range
in brackets.

| Operation | Before | With the rounding-cell theorem |
|---|---:|---:|
| binary32 format | 112.1 [109.1–114.2] | 111.3 [110.1–112.6] |
| binary32 parse | 44.9 [44.6–45.2] | 45.9 [45.2–46.8] |
| binary64 format | 121.2 [118.5–125.2] | 123.7 [122.6–130.0] |
| binary64 parse | 58.8 [57.7–59.4] | 58.5 [58.0–59.6] |

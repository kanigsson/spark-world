# Cox unrounded scaling and Żmij comparison

This optional driver builds an ordinary Ada prototype alongside the proved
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

The Ada prototype lives only in compare.gpr. The library's verification
receipt applies to float_text.gpr.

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

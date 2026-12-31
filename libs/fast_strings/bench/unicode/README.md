# Comparing Unicode implementations

This x86-64 benchmark compares [Fast_Strings](../../README.md) with
simdutf, ICU and u8u16. See the [algorithm, contracts and proofs](../../UNICODE.md).

## Running the benchmark

Run the commands from `libs/fast_strings` with the x86 backend.
Use a matching G++ with C++17, ICU development headers and libraries
(`pkg-config icu-uc`), and the full
[simdutf 9.5.1 source tree](https://github.com/simdutf/simdutf/releases/tag/v9.5.1).
The tree includes the original u8u16 competitor.

```sh
make bench-unicode-build SIMDUTF=/path/to/simdutf-9.5.1
taskset -c 4 ./obj/bench-unicode/run_bench > results.csv
```

`make bench-unicode` builds and runs without pinning a core. Local overrides for
`SIMDUTF`, `ICU_CFLAGS`, `ICU_LIBS` and `CXX` can go in ignored `local.mk`.
The benchmark checks output before timing and reports median input GiB/s
over seven batches of 256 calls. Each sample repeats a short phrase to just
over or exactly 64 KiB of UTF-8. The UTF-16 input has the same content.
Input generation, memory allocation and result comparisons are outside
the timed loop. Conversion includes validation in both directions.
The `fast_strings` rows use the public API. The `SSE` and
`portable` rows time the two alternative validators directly. The SSE
row is omitted if the CPU lacks the required instructions.
ICU supplies the two conversions and u8u16 supplies UTF-8 to UTF-16.
See [the driver](compare.cpp) for the exact inputs and calls.

## Extracting SPARK_SIMD

The same Fast_Strings benchmark ran before and after moving the SIMD
contracts and operations into [SPARK_SIMD](../../../../libs/spark_simd/README.md).
Five paired runs alternated order on CPU 4 of a Ryzen 9 3950X with GCC
16.2.1. Both binaries selected AVX2. The table gives median input GiB/s
on mixed text with warm buffers.

| Operation | Before extraction | With SPARK_SIMD |
| --- | ---: | ---: |
| Validate UTF-8 | 16.047 | 16.045 |
| UTF-8 to UTF-16 | 1.168 | 1.167 |
| UTF-16 to UTF-8 | 1.881 | 1.883 |

Across all seven samples, changes in the three public operations ranged
from −0.66% to +0.72% by median. Individual runs varied more. The AVX2
scan still loads two 32-byte vectors per 64-byte block and accumulates
errors in a YMM register.

## Integrated library

Median input GiB/s on mixed text, including validation. Five paired
runs alternated order on CPU 4 of a Ryzen 9 3950X with GCC 16.2.1.
Both builds selected AVX2. The standalone build used `73c9017`.

| Operation | Standalone SIMD | Fast_Strings | simdutf Haswell | ICU 74.2 |
|---|---:|---:|---:|---:|
| Validate UTF-8 | 15.954 | 16.031 | 18.109 | — |
| UTF-8 to UTF-16 | 1.159 | 1.163 | 2.723 | 1.176 |
| UTF-16 to UTF-8 | 1.870 | 1.872 | 4.095 | 1.880 |

The integrated portable and SSE validators reached 6.580 and 7.110 GiB/s
respectively. The largest median loss against the standalone build
across the seven samples was 1.1% on Japanese decoding.

## Historical measurements

The following runs predate integration into Fast_Strings. In these
results `SPARK` denotes the standalone SIMD implementation and
`fast_strings` denotes the original portable validator.

### Reusing the UTF-8 continuation mask

Median input GiB/s for UTF-8 to UTF-16 including validation. Five runs
per build alternated order on CPU 4 of a Ryzen 9 3950X, using GCC 16.2.1
and AVX2 dispatch. Each run used the warm buffers described above.

| Sample | `782ad61` | Shared mask | Change |
|---|---:|---:|---:|
| ASCII | 22.683 | 22.801 | +0.5% |
| Arabic | 1.385 | 1.622 | +17.1% |
| Chinese | 2.296 | 2.433 | +6.0% |
| Japanese | 1.804 | 2.063 | +14.4% |
| Korean | 1.314 | 1.481 | +12.7% |
| Mixed | 1.017 | 1.165 | +14.6% |
| Emoji | 0.870 | 0.871 | +0.1% |

On mixed input, ICU 74.2 reached 1.179 GiB/s and simdutf 9.5.1
Haswell reached 2.716 GiB/s. One shared-mask run fell to 0.768 GiB/s.
Separate loops for full windows and the short suffix avoid building
a padded 64-byte mask for short strings. GCC inlined the group decoder
in both loops, adding 4.6 KiB of code across the two backends.

### Transcoding after AVX2 dispatch

The decoder reuses the remaining byte count and checks the eighth
two-byte lead with a SIMD comparison. This avoids spilling the input
register to read one byte. The encoder defers width comparisons until
needed, keeps more intermediate words in registers and writes each
surrogate pair's four output bytes in one slice assignment.

Median input GiB/s for mixed text on a Ryzen 9 3950X with GCC 16.2.1,
using five runs per build pinned to CPU 4 and alternating build order.
Both SPARK builds selected AVX2. Haswell is from simdutf 9.5.1.

| Mixed text | `dac5d22` | Optimized | Change | Haswell | ICU 74.2 |
|---|---:|---:|---:|---:|---:|
| UTF-8 to UTF-16 | 0.875 | 1.024 | +17.0% | 2.734 | 1.185 |
| UTF-16 to UTF-8 | 1.718 | 1.884 | +9.7% | 4.129 | 1.903 |

Korean decoding gained 18.2% and emoji encoding gained 17.4%.
Chinese decoding and both ASCII rates changed by less than 1%.
Some encoding runs varied substantially, particularly for Japanese.
The measurements use warm buffers and include validation.

### AVX2 dispatch

The table gives median input GiB/s from five runs per build on a
Ryzen 9 3950X with GCC 16.2.1, pinned to CPU 4. The runs alternated
build order. The previous version at `f7ef96c` used 128-bit validation
kernels with `-march=native`, which already allowed AVX2 instructions.
The new measurements include the public dispatch. Haswell is the
simdutf 9.5.1 AVX2 implementation.

| Mixed text | `f7ef96c` | Dispatched | fast_strings | Haswell | ICU 74.2 |
|---|---:|---:|---:|---:|---:|
| Validate UTF-8 | 9.321 | 15.828 | 6.561 | 17.964 | — |
| UTF-8 to UTF-16 | 0.845 | 0.854 | — | 2.701 | 1.161 |
| UTF-16 to UTF-8 | 1.657 | 1.686 | — | 4.056 | 1.859 |

The new SSE4.1 fallback validated mixed text at 7.049 GiB/s on this
CPU. All six non-ASCII samples gained 70–72% in validation with AVX2
over the previous native build. Conversion gains were smaller, up
to 8.4% for Chinese UTF-8 to UTF-16. Korean decoding fell by 0.4%.

ASCII validation rose from 103.2 to 121.3 GiB/s. ASCII decoding
stayed near 22.4 GiB/s and encoding fell from 53.0 to 50.9 GiB/s.
The ASCII rates varied more between runs than the mixed validation rates.

### 128-bit optimization

On a Ryzen 9 3950X with GCC 16.2.1, mixed UTF-8 validation improved
by 43% over the proved baseline. The table gives median input GiB/s
from five runs per build pinned to CPU 4. The last two columns are
simdutf 9.5.1 backends measured alongside the optimized code.

| Mixed text | `1fe0001` | Optimized | fast_strings | Westmere | Haswell |
|---|---:|---:|---:|---:|---:|
| Validate UTF-8 | 6.542 | 9.340 | 6.577 | 9.053 | 18.093 |
| UTF-8 to UTF-16 | 0.783 | 0.845 | — | 2.420 | 2.710 |
| UTF-16 to UTF-8 | 1.573 | 1.663 | — | 3.584 | 4.085 |

Across the six non-ASCII samples, median validation rates rose by
42–44% and UTF-8 to UTF-16 rates by 6–17%. UTF-16 to UTF-8 improved
on mixed text but slowed on emoji from 0.534 to 0.523 GiB/s.
The ASCII results varied little relative to the spread across runs.

### Initial implementation

These measurements cover the initial implementation at `948a0fc`,
before the vector proofs. They were taken on a Ryzen 9 3950X with
GCC 16.2.1 and are in input GiB/s. Each cell is the median of three runs pinned to CPU 4. The
[full measurements](ryzen-3950x.csv) include all seven samples,
simdutf 9.5.1 Westmere and fallback, and u8u16.

| Operation and sample | SPARK | fast_strings | simdutf Haswell | ICU 74.2 |
|---|---:|---:|---:|---:|
| Validate mixed UTF-8 | 6.14 | 6.65 | 18.27 | — |
| ASCII UTF-8 to UTF-16 | 23.02 | — | 22.74 | 1.01 |
| Chinese UTF-8 to UTF-16 | 1.97 | — | 4.01 | 1.32 |
| Mixed UTF-8 to UTF-16 | 0.91 | — | 2.74 | 1.20 |
| ASCII UTF-16 to UTF-8 | 51.95 | — | 41.88 | 3.98 |
| Chinese UTF-16 to UTF-8 | 1.80 | — | 6.91 | 1.14 |
| Mixed UTF-16 to UTF-8 | 1.73 | — | 4.14 | 1.99 |

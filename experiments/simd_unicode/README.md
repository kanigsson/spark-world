# SIMD Unicode in SPARK

An x86-64 experiment based on section 4 of Daniel Lemire's
[Unicode at Gigabytes per Second](https://arxiv.org/pdf/2111.08692).
The Ada code calls GNAT vector intrinsics directly. No C or C++ library
is needed to use the transcoder.

## Using it

Add `with "simd_unicode.gpr"` to a local GNAT client project. The
library targets little-endian x86-64 with SSSE3 and SSE4.1. One binary
includes both the baseline and AVX2 implementations. The caller needs
no AVX2 compiler flags. Keep the rest of the application compatible
with the oldest CPU you intend to support.

```ada
declare
   Input : constant String := "caf" & Character'Val (195) & Character'Val (169);
   Buffer : Wide_String (1 .. Input'Length) := (others => Wide_Character'First);
   N : Natural;
   OK : Boolean;
begin
   SIMD_Unicode.To_UTF16 (Input, Buffer, N, OK);
   if OK then
      --  Buffer (1 .. N) holds four UTF-16 code units.
      pragma Assert (N = 4 and then Buffer (4) = Wide_Character'Val (233));
   end if;
end;
```

`String` holds UTF-8 bytes. `Wide_String` holds native UTF-16 code units,
including surrogate pairs. NUL and U+FEFF are data. The routines do no
normalization or byte swapping. A malformed input fails the whole conversion.
Reserve one word per input byte for `To_UTF16` and three bytes per input
word for `To_UTF8`. Both accept slices. Vector stores can write past the
logical end within the supplied capacity. Use the first `Written` elements
only on success. See [the API](src/simd_unicode.ads).

## Algorithm and proof boundary

* `Is_UTF8` is proved equivalent to a [scalar parser](src/utf8_model.ads)
  for every Ada string, including empty strings and slices. It uses three
  nibble lookups and checks the required continuation positions in parallel.
  The validation constants follow the lookup4
  algorithm in [simdutf](https://github.com/simdutf/simdutf/tree/v9.5.1)
  under [its MIT license](LICENSE-simdutf).
* `To_UTF16` validates 64-byte blocks and uses the 12-bit end mask to
  select a shuffle and a byte count. [Layouts](src/layouts.adb) builds
  all 4,096 entries and 209 gather masks at elaboration. The paths decode
  six characters of one or two bytes, four of up to three bytes, or three
  of up to four bytes. The last path emits surrogate pairs per lane.
  Each non-ASCII 64-byte window gets one continuation mask. After each
  group the decoder shifts the mask by the number of input bytes consumed.
  Successive windows overlap at character boundaries. The suffix shorter
  than 64 bytes uses a per-group mask and gets an explicit truncation
  check before any zero padding.
* `To_UTF8` packs eight words with one shuffle for one- and two-byte
  characters or two shuffles for groups containing three-byte characters.
  It handles surrogate pairs and the short tail one scalar at a time.
* Both converters use ordinary SPARK reductions and conversions on
  ASCII runs. Their contracts describe ASCII recognition and the exact
  value of every output element. The AVX2 validator checks a 256-byte
  ASCII prefix by combining eight vectors with OR and testing all high
  bits with one `VPTEST`.
* [Vectors](src/vectors.adb) proves the lane values of both string
  loads and stores and the little-endian relationship between bytes
  and 16-bit words. The 64-bit register view preserves all 16 bytes.
  The bytewise Boolean operations, zero test, one- to three-byte
  lookback across registers and the eight-byte widening shuffle in
  [the decoder](src/utf8_decode.adb) have functional proofs.
* The proof assumes the [instruction contracts](src/vectors.ads).
  The trusted bodies call GNAT intrinsics, adapt the signed register
  types and select the immediate operand for PALIGNR. GNATprove checks
  the signed register conversions for round-trip preservation. It
  ignores the compiler's `vector_type` attribute. The contracts build
  checks the instruction results at run time.
* Both transcoders have functional proofs of acceptance, output contents
  and length bounds. They share the same relation between a UTF-8 prefix
  and a UTF-16 prefix.

### CPU dispatch

[SIMD_Unicode](src/simd_unicode.adb) tests GCC's cached AVX2 feature
flag at each public entry point. [The project](simd_unicode.gpr) builds
the dispatcher and SSE backend with `-msse4.1` and enables `-mavx2` only
for the AVX2 units. The [generic backend](src/unicode_backend.adb) is
instantiated twice. Each instance has the same functional guarantees.
The dispatcher proves the AVX2 feature precondition before calling that
instance. The [CPU and OS feature test](src/simd_cpu.adb) is trusted.

The [AVX2 validator](src/utf8_lookup-avx2.adb) processes each 64-byte
block as two 32-byte vectors. The UTF-8 decoder uses the same checks
when it starts a new 64-byte window. Both transcoders use auto-vectorized
ASCII loops. The variable-width decoding and packing tables still work
on 128-bit groups, and both validators use the same 16-byte tail code.

The [256-bit instruction contracts](src/vectors-avx2.ads) model two
16-byte halves. `VPSHUFB` and `VPALIGNR` stay within each half.
`VPERM2I128` places the previous vector's high half and the current
vector's low half next to each other. The three alignments then supply
each half with its own history. The proof applies the same `Check_Half`
and `Lemma_Block` as the SSE implementation, including at byte 16
inside a vector and at byte 32 between vectors.

### UTF-8 validation proof

The public postcondition is `Is_UTF8'Result = UTF8_Model.Valid (Source)`.
The ghost parser consumes one complete scalar at a time. It rejects
overlong encodings, encoded surrogates, values above U+10FFFF, stray
continuations and incomplete sequences. Its proof relates that forward
scan to a [local rule](src/utf8_model.ads) that examines the current byte
and its three predecessors.

[UTF8_Lookup](src/utf8_lookup.adb) proves that each SIMD lane is zero
exactly when the local rule holds. [UTF8_Blocks](src/utf8_blocks.adb)
relates those lanes to source indices. At every block boundary, the last
three byte classes agree with the source and the accumulated error vector
is zero exactly when the whole prefix passed the local checks. All ASCII
bytes have the same effect on that history.

For each lane, the validator subtracts `0x60` from the byte two places
back and `0x70` from the byte three places back. Unsigned saturating
subtraction clamps negative results to zero. The high bit of the combined
result therefore marks exactly the `0xE0` and `0xF0` thresholds for a
required continuation. The proof uses the lane contract of `PSUBUSB`.
The high-nibble lookups use a word shift followed by a mask. The proved
identity `View (Native (X)) = X` in [Vectors](src/vectors.ads) lets
the word-to-byte conversion use the native register type so GCC can
keep the shift result in a vector register.

A lead at the end of the input can still be waiting for a continuation.
The validator therefore always checks a padded register, even when the
input ends on a register boundary. The first NUL detects truncation.
The proof shows that further padding cannot change the result.

### UTF-8 to UTF-16 proof

`To_UTF16` succeeds exactly when `UTF8_Model.Valid (Source)` holds.
On success, [UTF16_Model.Decoded](src/utf16_model.adb) relates all source
bytes to the first `Written` target words. It walks backwards by one
scalar, checks its UTF-8 width, reconstructs the scalar from payload bits
and checks one BMP word or both surrogates. The empty source matches
only an empty output. The ghost lemmas `Append` and `Last_Scalar` let
clients construct and decompose this relation.

* [Layouts](src/layouts.adb) tries the six-, four- and three-character
  layouts in order for each key. The pattern number encodes widths minus
  one in base 2, 3 or 4. The proof connects those digits to the byte
  count and every used shuffle lane, including zero fill.
* [UTF8_Groups](src/utf8_groups.adb) combines four 16-bit masks into
  one 64-bit value. Its proof tracks which source bytes the remaining
  bits describe after each shift. A group can start at offsets 0 through
  48, leaving at least 16 validated bytes available. Inverting the low
  16 bits and shifting right once gives 15 end bits. The last byte has
  no end bit, so the eight-pair path checks the last lead separately.
  [UTF8_Decode](src/utf8_decode.adb) proves the word values for all
  three uniform paths and all table paths.
* [UTF8_Transfer](src/utf8_transfer.adb) uses validation to identify each
  segment as a complete scalar. It connects the packed bits to the scalar
  arithmetic and proves that each consumed padding byte contributes one
  removable NUL. A real NUL inside the input stays in the result.
* [To_UTF16](src/unicode_backend.adb) restarts validation at a proved scalar
  boundary, so the omitted history cannot change any local check. The
  loop maintains the decoded prefix across overlapping validation windows
  and stores that may overwrite unused capacity.

### UTF-16 to UTF-8 proof

`To_UTF8` succeeds exactly when `UTF16_Model.Valid (Source)` holds.
Every high surrogate must immediately precede a low surrogate, and every
low surrogate must immediately follow a high surrogate. An unpaired
surrogate sets `Written` to zero. On success the first `Written` bytes
pass `UTF8_Model.Valid` and
`UTF16_Model.Decoded` relates that byte slice to the entire source.

* [UTF16_Lanes](src/utf16_lanes.adb) proves the width flags, surrogate
  test, payload bits and mask keys. The short path uses one bit per
  word. The triple path uses two bits per word and splits the keys
  between the low and high halves.
* [Layouts](src/layouts.adb) proves the offsets, counts and selected
  bytes for all 256 keys of each packing table. [UTF16_Pack](src/utf16_pack.adb)
  proves the actual shuffles put those bytes in UTF-8 order.
* [UTF16_Transfer](src/utf16_transfer.adb) reconstructs the scalar values
  from the emitted bytes. The caller proves that overlapping stores
  preserve all live bytes. The scalar path handles a short tail or a
  group containing surrogates, including a pair across a group boundary.
* [UTF16_Model](src/utf16_model.adb) proves that both prefixes in a
  decoded pair are well formed.

### Round-trip proofs

[SIMD_Unicode.Round_Trips](src/simd_unicode-round_trips.adb) calls the
public converters in both orders on valid input. Each proof passes
only the written slice to the second call. Both calls succeed, the
final length equals the original length, and the final slice equals the
source byte for byte or code unit for code unit. The buffers can have
different lower bounds.

The [proof clients](src/simd_unicode-round_trips.ads) reserve worst-case
capacity for both calls before the intermediate length is known. For
an input of length `N`, both require `N <= Natural'Last / 3` and room for
`3 * N` elements in the final buffer. The intermediate buffer needs
`N` words starting from UTF-8 or `3 * N` bytes starting from UTF-16.

The [uniqueness lemmas](src/utf16_model-uniqueness.ads) apply directly
to decoded prefixes of any length, without those allocation bounds.
Both work backwards one scalar at a time.

* `Same_Units` proves that a UTF-8 prefix determines a unique UTF-16
  prefix. Two different final UTF-8 widths would place a lead byte
  inside a sequence of continuations.
* `Same_Bytes` proves the converse. A final low surrogate requires
  a pair. The last unit or pair fixes the scalar, and the shortest-form
  UTF-8 rules fix its width and every payload byte.

The lemmas and proof clients are ghost code. They add no work to the
native conversion paths.

## Checking it

```sh
make build test test-contracts
make flow prove format-check
```

The contracts build runs [both proof clients](tests/round_trip_tests.adb)
on empty and mixed-width slices, including inputs ending at
`Positive'Last`. It runs the ghost parser and recursively checks prefixes.
It uses `-O2 -gnata` because those checks can take quadratic time. The native
benchmark omits ghost code and contract evaluation.

[Vector checks](tests/vector_checks.adb) exercise all 65,536 movemasks,
all 256 shuffle selectors, all 65,536 unsigned subtraction pairs in
each lane, both signed saturation limits, shifts and block boundaries.
On AVX2 machines [additional checks](tests/avx2_checks.adb) compare
the wider operations against the two halves, including cross-register
lookback and controls with bit 7 set. The codec tests compare UTF-8
validation with
[fast_strings](../../libs/fast_strings/README.md)
and conversion with GNAT's encoder and independently constructed UTF-16.
They cover every Unicode scalar, all 65,536 sequences of eight UTF-8 widths,
all two-byte inputs, lead and second byte pairs across block boundaries,
a stray continuation at each byte of a 256-byte ASCII prefix, mutations,
unpaired surrogates and slices ending at Positive'Last. U+FFFE
and U+FFFF are checked explicitly because GNAT's encoder rejects them.

## Comparing implementations

Use a matching G++ with C++17, ICU development headers and libraries
(`pkg-config icu-uc`), and the full
[simdutf 9.5.1 source tree](https://github.com/simdutf/simdutf/releases/tag/v9.5.1).
The tree includes the original u8u16 competitor.

```sh
make bench-build SIMDUTF=/path/to/simdutf-9.5.1
taskset -c 4 ./obj/bench/run_bench > results.csv
```

`make bench` builds and runs without pinning a core. Local overrides for
`SIMDUTF`, `ICU_CFLAGS`, `ICU_LIBS` and `CXX` can go in ignored `local.mk`.
The benchmark checks output before timing and reports median input GiB/s
over seven batches of 256 calls. Each sample repeats a short phrase to just
over or exactly 64 KiB of UTF-8. The UTF-16 input has the same content.
Input generation, memory allocation and result comparisons are outside
the timed loop. Conversion includes validation in both directions.
The `SPARK` rows use public dispatch. `SPARK-SSE` measures the
baseline validator directly. Only validation overlaps with fast_strings.
ICU supplies the two conversions and u8u16 supplies UTF-8 to UTF-16.
See [the driver](bench/compare.cpp) for the exact inputs and calls.

## Local measurements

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
[full measurements](bench/ryzen-3950x.csv) include all seven samples,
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

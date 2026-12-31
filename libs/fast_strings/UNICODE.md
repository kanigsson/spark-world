# Unicode in Fast_Strings

The portable and SIMD backends share the same scalar model and public
contracts. The SIMD algorithms build on section 4 of Daniel Lemire's
[Unicode at Gigabytes per Second](https://arxiv.org/pdf/2111.08692).
The library uses GNAT intrinsics and has no external Unicode dependency.

## Using it

Add `with "../../libs/fast_strings/fast_strings.gpr";` to the project and
`with Fast_Strings.Unicode;` to the Ada client. Use
`Fast_Strings.Is_UTF8` for validation alone. Conversion already validates
the input, so callers need only one call.

```ada
declare
   Input : constant String := "caf" & Character'Val (195) & Character'Val (169);
   Buffer : Wide_String (1 .. Input'Length) := (others => Wide_Character'First);
   N : Natural;
   OK : Boolean;
begin
   Fast_Strings.Unicode.To_UTF16 (Input, Buffer, N, OK);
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
only on success. See [the API](src/fast_strings-unicode.ads).

For SPARK clients, `Fast_Strings.Valid_UTF8`, `Unicode.Valid_UTF16` and
`Unicode.Decoded` are ghost predicates. The last relates a prefix of
a byte buffer to a prefix of a UTF-16 buffer. Both counts start at zero
regardless of slice bounds.

## Algorithm and proof boundary

* `Is_UTF8` is proved equivalent to a [scalar parser](src/unicode/fs_codecs-utf8_model.ads)
  for every Ada string, including empty strings and slices. It uses three
  nibble lookups and checks the required continuation positions in parallel.
  The validation constants follow the lookup4
  algorithm in [simdutf](https://github.com/simdutf/simdutf/tree/v9.5.1)
  under [its MIT license](LICENSE-simdutf).
* `To_UTF16` validates 64-byte blocks and uses the 12-bit end mask to
  select a shuffle and a byte count. [Layouts](src/x86/fs_codecs-layouts.adb) builds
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
* [SPARK_SIMD.SSE](../../libs/spark_simd/src/x86/spark_simd-sse.adb) proves
  the lane values of string loads and stores and the little-endian
  relationship between bytes and 16-bit words. The 64-bit register view preserves all 16 bytes.
  The bytewise Boolean operations, zero test, one- to three-byte
  lookback across registers and the eight-byte widening shuffle in
  [the decoder](src/x86/fs_codecs-utf8_decode.adb) have functional proofs.
* The x86 proof assumes the [instruction contracts](../../libs/spark_simd/src/x86/spark_simd-sse.ads).
  The trusted bodies call GNAT intrinsics, adapt the signed register
  types and select the immediate operand for PALIGNR. GNATprove checks
  the signed register conversions for round-trip preservation. It
  ignores the compiler's `vector_type` attribute. The contracts build
  checks the instruction results at run time.
* Both transcoders have functional proofs of acceptance, output contents
  and length bounds. They share the same relation between a UTF-8 prefix
  and a UTF-16 prefix.

### CPU dispatch

[The project](fast_strings.gpr) selects the x86 implementation for
x86-64 Linux and the portable implementation elsewhere. Use
`-XSPARK_SIMD_BACKEND=portable` to exclude the intrinsics, or
`-XSPARK_SIMD_BACKEND=x86` for another compatible x86-64 GNAT target.
`-XFAST_STRINGS_BACKEND=portable` selects the portable implementation
even when other clients build the x86 bindings.
The normal build needs no special application flags. The explicitly
host-specific `MODE=native` and `MODE=scalar` builds are for benchmarking.

In an x86 build the [validator](src/x86/fs_codecs-validation.adb) and
[converters](src/x86/fast_strings-unicode.adb) dispatch to AVX2,
SSSE3 with SSE4.1, or the portable implementation. Only the SIMD units
require instruction set flags. The [CPU and OS feature test](../../libs/spark_simd/src/x86/spark_simd-cpu.adb)
is trusted. The dispatcher proves the feature preconditions on each
call. Validation and its dependencies are pure. Only conversion needs
the shuffle tables, built in a [baseline unit](src/x86/fs_codecs-tables.ads)
before dispatch.

The [portable validator](src/unicode/fs_codecs-portable.adb) retains
the original ASCII prefix scan and overlapping byte checks. Its
`Equivalent` lemma proves that those checks and the terminal completeness
test agree with the scalar parser. The [portable converters](src/unicode/fs_codecs-scalar_codec.adb)
decode one scalar at a time and reuse the SIMD encoder's scalar path.
The SIMD paths below are [generic](src/x86/fs_codecs-unicode_backend.adb) and share
the same acceptance and output contracts.

The [AVX2 validator](src/x86/fs_codecs-utf8_lookup-avx2.adb) processes each 64-byte
block as two 32-byte vectors. The UTF-8 decoder uses the same checks
when it starts a new 64-byte window. Both transcoders use auto-vectorized
ASCII loops. The variable-width decoding and packing tables still work
on 128-bit groups, and both validators use the same 16-byte tail code.

The [256-bit instruction contracts](../../libs/spark_simd/src/x86/spark_simd-avx2.ads) model two
16-byte halves. `VPSHUFB` and `VPALIGNR` stay within each half.
`VPERM2I128` places the previous vector's high half and the current
vector's low half next to each other. The three alignments then supply
each half with its own history. The proof applies the same `Check_Half`
and `Lemma_Block` as the SSE implementation, including at byte 16
inside a vector and at byte 32 between vectors.

### UTF-8 validation proof

The public postcondition is `Is_UTF8'Result = Valid_UTF8 (S)`.
The specification parser consumes one complete scalar at a time. It rejects
overlong encodings, encoded surrogates, values above U+10FFFF, stray
continuations and incomplete sequences. Its proof relates that forward
scan to a [local rule](src/unicode/fs_codecs-utf8_model.ads) that examines the current byte
and its three predecessors.

[UTF8_Lookup](src/x86/fs_codecs-utf8_lookup.adb) proves that each SIMD lane is zero
exactly when the local rule holds. [UTF8_Blocks](src/x86/fs_codecs-utf8_blocks.adb)
relates those lanes to source indices. At every block boundary, the last
three byte classes agree with the source and the accumulated error vector
is zero exactly when the whole prefix passed the local checks. All ASCII
bytes have the same effect on that history.

For each lane, the validator subtracts `0x60` from the byte two places
back and `0x70` from the byte three places back. Unsigned saturating
subtraction clamps negative results to zero. The high bit of the combined
result therefore marks exactly the `0xE0` and `0xF0` thresholds for a
required continuation. The proof uses the lane contract of `PSUBUSB`.
`High_Nibbles` uses a word shift followed by a mask. `Fold_Or` reduces
the AVX2 error accumulator to 16 bytes while preserving the zero test. The proved
identity `View (Native (X)) = X` in [SPARK_SIMD.SSE](../../libs/spark_simd/src/x86/spark_simd-sse.ads) lets
the word-to-byte conversion use the native register type so GCC can
keep the shift result in a vector register.

A lead at the end of the input can still be waiting for a continuation.
The validator therefore always checks a padded register, even when the
input ends on a register boundary. The first NUL detects truncation.
The proof shows that further padding cannot change the result.

### UTF-8 to UTF-16 proof

`To_UTF16` succeeds exactly when `Valid_UTF8 (Source)` holds.
On success, [UTF16_Model.Decoded](src/unicode/fs_codecs-utf16_model.adb) relates all source
bytes to the first `Written` target words. It walks backwards by one
scalar, checks its UTF-8 width, reconstructs the scalar from payload bits
and checks one BMP word or both surrogates. The empty source matches
only an empty output. The ghost lemmas `Append` and `Last_Scalar` let
clients construct and decompose this relation.

* [Layouts](src/x86/fs_codecs-layouts.adb) tries the six-, four- and three-character
  layouts in order for each key. The pattern number encodes widths minus
  one in base 2, 3 or 4. The proof connects those digits to the byte
  count and every used shuffle lane, including zero fill.
* [UTF8_Groups](src/x86/fs_codecs-utf8_groups.adb) combines four 16-bit masks into
  one 64-bit value. Its proof tracks which source bytes the remaining
  bits describe after each shift. A group can start at offsets 0 through
  48, leaving at least 16 validated bytes available. Inverting the low
  16 bits and shifting right once gives 15 end bits. The last byte has
  no end bit, so the eight-pair path checks the last lead separately.
  [UTF8_Decode](src/x86/fs_codecs-utf8_decode.adb) proves the word values for all
  three uniform paths and all table paths.
* [UTF8_Transfer](src/x86/fs_codecs-utf8_transfer.adb) uses validation to identify each
  segment as a complete scalar. It connects the packed bits to the scalar
  arithmetic and proves that each consumed padding byte contributes one
  removable NUL. A real NUL inside the input stays in the result.
* [To_UTF16](src/x86/fs_codecs-unicode_backend.adb) restarts validation at a proved scalar
  boundary, so the omitted history cannot change any local check. The
  loop maintains the decoded prefix across overlapping validation windows
  and stores that may overwrite unused capacity.

### UTF-16 to UTF-8 proof

`To_UTF8` succeeds exactly when `Valid_UTF16 (Source)` holds.
Every high surrogate must immediately precede a low surrogate, and every
low surrogate must immediately follow a high surrogate. An unpaired
surrogate sets `Written` to zero. On success the first `Written` bytes
pass `Valid_UTF8` and
`Decoded` relates that byte slice to the entire source.

* [UTF16_Lanes](src/x86/fs_codecs-utf16_lanes.adb) proves the width flags, surrogate
  test, payload bits and mask keys. The short path uses one bit per
  word. The triple path uses two bits per word and splits the keys
  between the low and high halves.
* [Layouts](src/x86/fs_codecs-layouts.adb) proves the offsets, counts and selected
  bytes for all 256 keys of each packing table. [UTF16_Pack](src/x86/fs_codecs-utf16_pack.adb)
  proves the actual shuffles put those bytes in UTF-8 order.
* [UTF16_Scalar](src/unicode/fs_codecs-utf16_scalar.adb) reconstructs scalar
  values from the emitted bytes. [UTF16_Transfer](src/x86/fs_codecs-utf16_transfer.adb)
  lifts the result to packed groups. The caller proves that overlapping stores
  preserve all live bytes. The scalar path handles a short tail or a
  group containing surrogates, including a pair across a group boundary.
* [UTF16_Model](src/unicode/fs_codecs-utf16_model.adb) proves that both prefixes in a
  decoded pair are well formed.

### Round-trip proofs

[Fast_Strings.Unicode.Round_Trips](src/fast_strings-unicode-round_trips.adb) calls the
public converters in both orders on valid input. Each proof passes
only the written slice to the second call. Both calls succeed, the
final length equals the original length, and the final slice equals the
source byte for byte or code unit for code unit. The buffers can have
different lower bounds.

The [proof clients](src/fast_strings-unicode-round_trips.ads) reserve worst-case
capacity for both calls before the intermediate length is known. For
an input of length `N`, both require `N <= Natural'Last / 3` and room for
`3 * N` elements in the final buffer. The intermediate buffer needs
`N` words starting from UTF-8 or `3 * N` bytes starting from UTF-16.

The [uniqueness lemmas](src/unicode/fs_codecs-utf16_model-uniqueness.ads) apply directly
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
make test-portable prove-portable
```

The contracts build runs [both proof clients](tests/round_trip_tests.adb)
on empty and mixed-width slices, including inputs ending at
`Positive'Last`. It runs the ghost parser and recursively checks prefixes.
It uses `-O2 -gnata` because those checks can take quadratic time. The native
benchmark omits ghost code and contract evaluation.

Run `make -C ../../libs/spark_simd test test-contracts` for the
[instruction tests](../../libs/spark_simd/README.md#proof-and-tests).
The [window tests](tests/x86/window_checks.adb) move a continuation
through all 64 positions and check the mask after each shift.
The codec tests compare both validators with an independent
[scalar decoder](tests/decodes.adb) and conversion with GNAT's encoder and independently constructed UTF-16.
They cover every Unicode scalar, all 65,536 sequences of eight UTF-8 widths,
all two-byte inputs, lead and second byte pairs across block boundaries,
a stray continuation at each byte of a 256-byte ASCII prefix, mutations,
unpaired surrogates and slices ending at Positive'Last. U+FFFE
and U+FFFF are checked explicitly because GNAT's encoder rejects them.

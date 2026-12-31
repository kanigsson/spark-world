# Fast_Strings

`Fast_Strings` operates on ordinary Ada `String` values and slices. It treats
each `Character` as one byte, including embedded NUL. The root package uses
constant extra space in normal and native builds and requires no padding
or special alignment.

Add `with "../../libs/fast_strings/fast_strings.gpr";` to a spark-world
client project. For example, given `with Fast_Strings; use Fast_Strings;`

```ada
declare
   Line : String := "ID=Ab-C";
   Sep  : constant Natural := Find (Line, '=');
begin
   if Sep in Line'First .. Line'Last - 1 then
      To_Lower_ASCII (Line (Sep + 1 .. Line'Last));
      Replace (Line, '-', '_');
   end if;
   pragma Assert (Line = "ID=ab_c");
end;
```

| Operation | Result or effect |
| --- | --- |
| `Find (S, Item)`, `Reverse_Find (S, Item)` | First or last matching index in the original bounds of S, or zero if absent |
| `Find (S, Pattern)`, `Reverse_Find (S, Pattern)` | First or last starting index of a byte string, including overlapping occurrences. Zero for an empty or absent pattern |
| `Count (S, Item)` | Number of occurrences |
| `Replace (S, From, To)` | Replace every occurrence in place |
| `Is_ASCII (S)` | True if every byte is in 0 .. 127, including for an empty S |
| `Is_UTF8 (S)` | True for complete UTF-8 encodings of Unicode scalar values, including the empty string |
| `To_Lower_ASCII (S)`, `To_Upper_ASCII (S)` | Convert ASCII letters in place, preserving all other bytes |

[Fast_Strings.Maps](src/fast_strings-maps.ads) treats a string as a
sequence of bytes. `Members ("aab")` builds a membership table for
`a` and `b`. Use `Find (S, Set)` for the first member or
`Find (S, not Set)` for the first nonmember. For a translation, start
with `Identity`, override entries and call `Translate` in place.
Each original byte is looked up once, so swapping two bytes works.

[Fast_Strings.Caseless](src/fast_strings-caseless.ads) compares strings
in lexicographic order after folding ASCII uppercase letters to lowercase.
`Compare` returns `Same` exactly when `Equal` holds. The ghost procedure
`Equal_Hashes` proves those keys have the same 32-bit FNV-1a hash.
`Lower_Map` supplies the same folding table to `Maps.Translate`.
All bytes above 127 are preserved.

Run `make test-bytes prove-bytes` with the [pinned FSF tools](../../tools/toolchain.mk)
for focused tests and functional proofs.

The [specification](src/fast_strings.ads) gives the exact postconditions.
GNATprove checks functional correctness, absence of runtime errors
and termination. The x86 backend uses [SPARK_SIMD](../../libs/spark_simd/README.md)
and trusts its CPU feature check and single-instruction contracts. The
portable backend uses ordinary SPARK throughout. The test and benchmark
drivers are outside the proof.

Search skips blocks of 256 bytes when no byte matches. Substring search
starts with the first byte of the pattern. After a false positive it uses
a mismatching byte, then tests the first, middle and last bytes together
at 128 possible starts. Full slice equality decides a match. Worst-case
time is still proportional to the product of the two lengths when the
filters repeatedly pass.

Count sums blocks of 224 bytes before widening. Even an all-match block
fits in an 8-bit counter. The proof relates each subtotal to the same
prefix count as the tail loop.

## Unicode

`Fast_Strings.Is_UTF8` accepts exactly complete sequences of Unicode
scalars. On x86-64 Linux the normal build selects AVX2, SSSE3 with
SSE4.1, or the original portable validator at run time. Other targets
default to portable code. Set `-XSPARK_SIMD_BACKEND=portable` to exclude x86
bindings from the whole build. `-XFAST_STRINGS_BACKEND=portable` selects
portable Fast_Strings independently of other SIMD clients. Both builds
have the same public API.

[Fast_Strings.Unicode](src/fast_strings-unicode.ads) converts between
UTF-8 in `String` and native UTF-16 code units in `Wide_String`. Both
procedures take `(Source, Target, Written, Success)`. The caller provides
the destination. Reserve at least one UTF-16 unit per input byte for
`To_UTF16`, or three bytes per input unit for `To_UTF8`. On success,
read the first `Written` elements. Malformed input returns `False` and
zero with unspecified destination contents. Both conversions include
validation and preserve embedded NUL and BOM characters.

See [the example, proof and dispatch details](UNICODE.md) and the
[comparison driver](bench/unicode/README.md).

## Building and checking

Run these targets in `libs/fast_strings` with GNAT, GPRbuild and GNATprove.

- `make build` produces a static library at `-O3` with ordinary runtime checks.
- `make test` checks the optimized library against independent byte operations.
- `make test-contracts` also executes contracts and loop invariants. Use this
  mode on small inputs. Checking every prefix can take quadratic time and the
  ghost count uses stack space proportional to the prefix length.
- `make flow prove format-check` runs the repository's pinned tools.
- `make test-portable prove-portable` checks the portable code explicitly.
- `make test-native` tests the host-specific `-O3 -march=native` build.

## Measuring performance

For the x86 Unicode comparison with simdutf, ICU and u8u16, run
`make bench-unicode SIMDUTF=/path/to/simdutf-9.5.1`.
See [dependencies and measurements](bench/unicode/README.md).

`make bench` requires a C compiler. It runs the same SPARK source twice,
first with GCC vectorization disabled, then with native optimization.
The C column uses a one-based wrapper around libc `memchr` for search and
optimized C loops for counting and replacement. Both C builds use
`-O3 -march=native`. GCC can lower Ada string
equality to a call to `memcmp`.

Each entry is the best of three batches in nanoseconds per call on a
reused, 64-byte-aligned buffer. Search covers misses and hits at both
ends. Counting and replacement match one byte in eight. Replacement
alternates directions to keep the match density constant. These are
warm-buffer microbenchmarks, sensitive to the CPU, compiler and input size.
Short searches and early hits can favor scalar code.

### Comparing with simdutf, StringZilla and Std.Byte_Ops

With a checkout of the experimental Ada runtime `std` at `35db832` and
a C++17 compiler that accepts its build flags, run

```sh
make bench-std STD_PROJECT=/path/to/checkout/std/std.gpr
```

The optional target builds the runtime in `obj/runtime/` using its PROD
Ada settings and `-O3 -march=native` for C and C++. It links the native
SPARK library and checks both implementations against expected results
for every timed batch. It uses the runtime's bundled StringZilla 4.6.0
and simdutf 9.5.1. The library and ordinary targets have no dependency on
the runtime. Set `STD_PROJECT` in an untracked `local.mk` to reuse a checkout.

| Rows | Library column |
| --- | --- |
| FIND | simdutf `simdutf_find` |
| RFIND | StringZilla `sz_rfind_byte` |
| COUNT | `Std.Byte_Ops.Count` on a borrowed buffer prepared before timing |
| ASCII | simdutf `simdutf_validate_ascii` |
| SUB, RSUB | StringZilla `sz_find`, `sz_rfind` |
| UTF8 | simdutf `simdutf_validate_utf8` |

FIRST and LAST refer to positions in the buffer in both directions.
Count covers no matches, one every 1,024 bytes, one every eight and all
matches, starting at byte one. This exercises both repeated searches
and the runtime's dense `std_count_byte` path. After two consecutive
gaps of at most 256 bytes the runtime counts up to 2,048 bytes at a time.

Substring cases search for `xyz123` in an all-`a` buffer with or without a
single inserted match, `aaaaax` in the same fill (PREFIX), and `there ` in
repeated `the three trees ` (TEXT). MIXED uses six ASCII bytes followed by
a two-byte é. BAD cases use byte FF.

### Results on a Ryzen 9 3950X

These historical results use the portable UTF-8 validator before SIMD
integration. Times are medians in microseconds per 1 MiB call across five runs
of the native comparison on Linux with GCC 16.2.1. The library column
uses the operation mapping above. Smaller times are better.

| Input | SPARK | Library |
| --- | ---: | ---: |
| Forward byte miss | 11.18 | 14.97 |
| Reverse byte miss | 11.00 | 13.74 |
| Count, no matches | 14.28 | 14.88 |
| Count, one per 1,024 | 14.24 | 36.18 |
| Count, one per eight | 14.34 | 23.55 |
| Count, all matches | 14.39 | 19.72 |
| ASCII, valid | 11.22 | 10.97 |
| Forward substring miss | 11.10 | 37.03 |
| Reverse substring miss | 11.36 | 41.38 |
| Forward substring, TEXT | 47.42 | 76.23 |
| Reverse substring, TEXT | 41.10 | 41.48 |
| UTF-8, ASCII only | 11.28 | 11.13 |
| UTF-8, MIXED | 147.76 | 54.02 |

Forward TEXT varied from 36.87 to 103.00 µs for StringZilla and from
46.87 to 52.22 µs for SPARK. At 4 KiB StringZilla won that case, 176 ns
to 220 ns. simdutf also had a clear lead on mixed UTF-8 and short ASCII
buffers. The results depend on vectorization. With vectorization disabled
a 1 MiB byte miss took 594 µs, up from 248 µs in the original loop.
With the default portable `-O3` build it fell from 248 µs to 18 µs.

## Lexical paths

`Fast_Strings.Paths` works on Unix path bytes without filesystem access.
`Trim_End` removes trailing slashes while retaining the root. `Basename`
and `Dirname` split the trimmed path. Root has an empty basename and a
bare name has an empty directory. `Extension` omits the last dot and
treats a leading dot as part of the name.

`Join` keeps the parent's spelling, inserting a slash only when needed.
An absolute child replaces the parent. An empty argument contributes
nothing. Check `Fits` before combining very large strings. The
[files CLI](../../apps/files) uses both joining and trailing slash removal.

Run `make test-transform prove-transform` with the pinned FSF toolchain.

`Normalize` collapses repeated separators, removes `.` and cancels a
normal component followed by `..`. Unmatched parents remain in relative
paths and stop at the root in absolute paths. Empty relative results
become `.`. This is purely lexical. Symlinks can change the meaning of
a path, so never use normalization to enforce filesystem confinement.

The proof compares the forward scan against a recursive component fold.
Normalization uses space proportional to the input length and may copy
a growing prefix once per component.

## Literal replacement

`Fast_Strings.Rewriting.Replace_All` consumes each nonempty needle
left to right, skipping overlapping matches. Replacement bytes are
never scanned. An empty replacement deletes matches. Pass a writable
String and inspect the returned `Fast_Strings.Buffers.Cursor`. Its
`Consumed` and `Written` fields are counts, independent of slice bounds.
The next piece is left entirely unconsumed if it does not fit. Bytes
beyond the written prefix are unchanged. To guarantee progress, provide
space for the larger of one byte and one complete replacement.

For streams, pass `Final => False` until EOF. Keep the suffix starting
at byte offset `Stop.Consumed` and prepend it to the next input chunk.
When that suffix has at least `Needle'Length` bytes, drain it with fresh
output space before reading more input. Otherwise retain at most
`Needle'Length - 1` bytes across reads. At EOF use `Final => True` and
retry until all input is consumed. The library has no hidden state.

For example, with needle `abc` and replacement `!`, the first chunk
`xab` emits `x` and leaves `ab` unconsumed. If the next and final chunk
is `cy`, submit `abcy` with `Final => True` to emit `!y`. The
[partition tests](tests/test_rewriting.adb) show the complete loop.

The ghost procedure `Compose` embeds a chunk's trace into an arbitrary
larger input with the same bytes at the cursor. Starting from the last
chunk and composing backwards gives a trace of the collected output on
the full input. `Unique` proves that any two such traces reaching the same
input offset have identical output. Tests compare every partition of
short inputs against a single call with ample space.

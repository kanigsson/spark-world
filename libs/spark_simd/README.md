# SPARK_SIMD

SPARK_SIMD models integer operations on 128-bit and 256-bit x86 vectors.
The public values are ordinary Ada arrays. Each operation has a SPARK
contract describing the result in terms of bytes, words or mask bits.
The library uses GNAT intrinsics and has no dependency on a string codec.

| Package | Public model and operations |
| --- | --- |
| [SPARK_SIMD.CPU](src/x86/spark_simd-cpu.ads) | Baseline checks for SSSE3 with SSE4.1, and for AVX2 with OS support |
| [SPARK_SIMD.SSE](src/x86/spark_simd-sse.ads) | 16 bytes or eight little-endian words, string and wide string loads and stores, shuffles, masks, comparisons, shifts, packing, interleaving, saturation, bitwise operations and lookback |
| [SPARK_SIMD.AVX2](src/x86/spark_simd-avx2.ads) | Two 16-byte halves, 32-byte loads and stores, shuffles, word shifts, saturation, bitwise operations, zero tests, lookback and half permutation |

## Calling from SPARK

Import `with "../../libs/spark_simd/spark_simd.gpr";` in the client project.
Compile the dispatcher at the baseline. Put operations that use intrinsics
in separately compiled units and set their switches in the client's
`Compiler` package. The project exports `SPARK_SIMD.SSE` and `SPARK_SIMD.AVX`
as switch lists including `-msse4.1` and `-mavx2`, respectively.

For example, this function tests the high bit of each byte in a 16-byte
slice. Compile `all_ascii.adb` with
`for Switches ("all_ascii.adb") use SPARK_SIMD.SSE;`.

```ada
with Interfaces; use type Interfaces.Unsigned_8;
with SPARK_SIMD.CPU;
with SPARK_SIMD.SSE; use SPARK_SIMD.SSE;

function All_ASCII (S : Octets) return Boolean
  with SPARK_Mode,
       Pre  => SPARK_SIMD.CPU.Has_SSE41,
       Post => All_ASCII'Result = (for all C of S => C <= ASCII.DEL)
is
   Top : constant Bytes := Load (S) and Bytes'(others => 128);
begin
   pragma Assert (for all I in Lane => (Top (I) = 0) = (S (I + 1) <= ASCII.DEL));
   return All_Zero (Top);
end All_ASCII;
```

Check `CPU.Has_SSE41` before calling this function. For an AVX2 routine
use `CPU.Has_AVX2`. The caller owns dispatch and the fallback. The
[Fast_Strings validator](../../libs/fast_strings/src/x86/fs_codecs-validation.adb)
shows both checks. Keep target-specific routines out of line because
the compiler can use those instructions anywhere in a target-specific unit.

The project selects the x86 packages on x86-64 Linux. Use
`-XSPARK_SIMD_BACKEND=x86` to opt in on another compatible GNAT target.
Elsewhere, or with `-XSPARK_SIMD_BACKEND=portable`, only the empty root
package is built. This lets clients select their portable sources with
`SPARK_SIMD.Backend` in their project files.

## Lane semantics

* `Load` takes a fixed-length slice with any lower bound and alignment.
  Its first element becomes lane zero. `Store` returns a one-based string.
  `W` and `B` reinterpret the same 128 bits as words and bytes.
* `Greater` and `Above` compare signed values. `Saturating_Sub` clamps
  unsigned differences at zero. `Pack` saturates signed words to signed
  bytes. The public arrays use unsigned elements for all bit patterns.
* `Shuffle` uses the low four bits of each control byte as an index.
  Bit 7 selects zero. AVX2 shuffles and alignments stay in each half.
  For a contiguous stream, `Previous (X, Bridge (Prev, X), N)` supplies
  the preceding one, two or three bytes across both boundaries. Reuse
  the bridge for several offsets.
* `High_Nibbles` shifts every byte independently. `Blend_Bytes` takes
  alternating low and high bytes from two word vectors. `Fold_Or` combines
  the halves of a pair and proves the result is zero exactly when the
  entire input was zero. Both widths of `or` expose the analogous fact.
* Use `Hold` and `Value` for an AVX2 loop accumulator when GCC would
  otherwise spill the two halves. The round trip preserves every byte.

## Proof and tests

On x86-64 Linux, run the following in `libs/spark_simd`.

```sh
make build test test-contracts
make flow prove format-check
```

GNATprove assumes the CPU feature tests and the postconditions of
single-instruction wrappers. Their bodies use `SPARK_Mode => Off` in
the private implementation. It checks the representation conversions,
including signed register round trips, and proves the derived operations
from those contracts. It ignores GCC's `vector_type` attribute. The
contracts build checks the results of the wrappers on real hardware.

[128-bit tests](tests/vector_checks.adb) cover all movemasks, all byte
pairs for subtraction and signed comparison, every shuffle selector,
word operations and conversions. [AVX2 tests](tests/avx2_checks.adb)
compare results with independent halves, exercise every alignment of a
32-byte slice and check the cross-register history. The baseline
[test driver](tests/simd_tests.adb) skips unsupported instructions.

# Float_Text

Float_Text converts finite IEEE 754 binary32 and binary64 values to shortest
decimal text and parses decimal text with round-to-nearest, ties-to-even. The
SPARK interface takes unsigned encoding bits. This preserves negative zero
and makes binary32 rounding independent of the host's Long_Float precision.

```ada
with Float_Text;       use Float_Text;
with Float_Text.Codec; use Float_Text.Codec;

--  Format (Binary32, 16#3DCC_CCCD#) = "1e-1"
--  Parse (Binary64, "-0.0").Raw = 16#8000_0000_0000_0000#
--  Parse (Binary32, "16777217").Raw = 16#4B80_0000#
```

Format accepts either sign and requires a finite encoding of the selected
width. Binary32 occupies the low 32 bits. A nonzero result has one digit before
the point, a fractional part when needed, and a lowercase exponent when the
scientific exponent is nonzero. Zero is `0` or `-0`. Among shortest
coefficients the formatter chooses the closest, with an even last digit on a
tie. For example, `1e3` and `1.2e1` both use this scientific spelling.

Parse consumes the entire String. Its grammar is
`[+-]?([0-9]+(\.[0-9]*)?|\.[0-9]+)([eE][+-]?[0-9]+)?`.
An `Ok` result carries the finite bits. Underflow can produce signed zero.
`Overflow` starts at the midpoint above the maximum finite magnitude.
`Invalid` covers malformed text, including whitespace and special-value
names. Slices with arbitrary legal String bounds are supported.

`Float_Text.Native` converts between these encodings and IEEE hosts' Float
and Long_Float. Its ordinary Ada body contains the four unchecked conversions.
`Float_Text.Reference` provides the same text API for comparison.
`Float_Text.Exact` exposes its integer model and numerical contracts.

Two alternative implementations use the same finite-bit interface.
`Float_Text.Unrounded` formats and parses with Cox's unrounded scaling.
`Float_Text.Zmij.Format` implements the portable upstream Żmij `yy`
formatter for binary32 and binary64. All three formatters use the same
scientific spelling. The [comparison notes](comparison/README.md) give
the proof boundaries, correctness checks and benchmark procedure.

## Why the conversions round correctly

**Reference arithmetic.** A coordinate unit is ten to the power −150 or
−1075. Every supported value and binary midpoint is integral in its format's
units. For a biased exponent field F, the upper midpoint lies exactly
`5**Places * 2**(max(1,F)-1)` units above the center. At a normal power of two
above the smallest normal, the lower distance is half that amount. The zero
and maximum-finite upper midpoints also follow this formula. An odd encoding
excludes both midpoint ties. An even encoding includes them.

For background on midpoint margins and shortest decimal conversion, see [Juckett’s Dragon4 description](https://www.ryanjuckett.com/printing-floating-point-numbers-part-2-dragon4/).

The reference parser compares the floor of the decimal coordinate and a
nonzero-tail flag with these integer midpoints. A binary search maintains the
two surrounding boundary comparisons. The reference formatter searches for
the coarsest decimal grid intersecting the closed interval of admissible
integer coordinates. Only the two grid points bracketing the center can be the
nearest feasible point. Every coarser grid is a subset of the preceding one.

**Cached formatting.** Write the magnitude as M times two to the power E.
The initial decimal unit is ten to the power
`floor(log10(2**E))-1`. One binary ulp spans between 10 and 100 such units.
The two boundaries are obtained by scaling `4*M-2` and `4*M+2` by
`2**(E-2)`, with `4*M-1` for the narrower lower gap. Scaling `8*M` gives
twice the center. A shared table encloses each power of ten with 131
significand bits. Two fixed-width products recover the integer part and the
information needed for an exact tie. If the enclosure leaves the floor
ambiguous, the exact formatter resolves it.

On the initial grid, round the lower bound up and the upper bound down,
accounting for open endpoints. Moving one decimal place divides the upper
coefficient by ten with downward rounding and the lower coefficient by ten
with upward rounding. Stop at the last nonempty interval. Dividing twice the
center in parallel retains whether it is exactly integral. This determines
which integer is closest, including a halfway tie or a closest point outside
the feasible interval.

Within a decimal decade, coarsening the grid removes one significant digit.
A cell spanning a decade boundary contains the one-digit power of ten. For a
binary significand of at least ten, the upper half-ulp is at most 5% of the
center. If the center is below that power, it therefore exceeds 0.95 times
the power and the nearest one-digit choice is the power itself. The symmetric
argument for a center above the power follows from the lower half-ulp bound.
The digit-count audit covers the first 129 subnormal magnitudes in each width,
including every smaller significand.

**Cached parsing.** The scanner keeps the first 18 significant digits, their
decimal order and a flag for any nonzero tail. Scaling the retained prefix
and its possible successor by the cached lower and upper multipliers encloses
the complete input. Each endpoint is rounded on its own normal or subnormal
binary grid. If both endpoints give the same encoding, monotonicity makes
that encoding valid for the entire interval. If they select neighbouring
encodings, comparing the full input with their common midpoint decides the
result. Wider intervals use the reference search.

The scanner consumes arbitrarily long input with constant auxiliary storage.
It saturates an explicit exponent only after even a full String of opposing
mantissa digits could no longer bring it back into range. The fallback stores
at most 1,476 digits of the scaled integer and one sticky bit. Both
cached algorithms use native 128-bit integer products. Their shared table is
immutable and there is no per-client constructor.

## Verification and measurement

Use matching FSF GNAT, GPRbuild and GNATprove installations. Run the following targets from this directory.

```sh
make test
make test-contracts
make differential
make flow
make prove
make bench
make format-check
```

The differential target needs Python 3 and a C++20 compiler with floating
`std::to_chars`. It compares shortest images at the original precision with
libstdc++, and parsing with libc's `strtof` and `strtod`. It also constructs
exact midpoints and their neighbours. The independent rational audit decodes
host bits, enumerates feasible coefficients by digit count across decades, and
checks closest selection. The power-table check reads every checked-in row and
evaluates the defining inequalities with exact fractions.

### Proof status by variant

The forced GNATprove FSF 16.1.0 run discharged all 980 project checks
(112 by flow analysis and 868 by provers), with zero justified or unproved
checks. The SPARK conversion routines have proofs of run-time safety and
termination. Their functional contracts cover different parts of conversion.

| Variant | Proved in SPARK | Remaining numerical proof |
|---|---|---|
| Exact reference | `Round` selects the ties-to-even rounding cell for an exact decimal coordinate and sticky bit. `Shortest` selects the closest coefficient on the coarsest feasible grid, with even decimal ties. Rounding that numerical decimal recovers the original finite magnitude. | Derive minimum significant-digit count and closest selection across decades from the grid criterion, and lift numerical recovery through text rendering and scanning. |
| Original cached codec | Fixed-width multiplication bounds the product between two integers at most one apart. Endpoint projection, coarsest-grid coefficient choice and ties-to-even mantissa rounding have functional contracts. | Connect the certified powers and computed intervals to the exact decimal input and prove that the complete fast formatter and parser agree with the reference. The parser's `Pack` contract bounds its encoding by infinity. |
| Cox unrounded scaling | Every caller satisfies the scaling domain, and the optimized kernel equals the full corrected product. The formatter's shortcuts and general path satisfy the same closest/coarsest-grid contract. For a retained decimal prefix, `Pack` places the result between the two correct midpoints in the full-product model, including ties, underflow and overflow. | Exact rational certificates in Python connect the model to powers of ten and the actual binary and decimal grids. The arbitrary-length scanner, prefix/tail decision and renderer still need a composed public text-level proof. |
| Portable Żmij `yy` (formatting only) | Exponent and shift bounds, lossless significand shifting, the limbs of the retained product, and output sign and signed-zero spelling. | Prove that the final coarse/fine candidate classifier always selects the shortest, closest round-tripping decimal, including asymmetric power-of-two cells. The upstream Lean theorem covers regularly spaced binary64 values in its own model. |

The shared text-level obligation is to give an arbitrary accepted String an
exact decimal meaning and prove that scanning and rendering preserve it.
That would support a public `Parse (Format (raw))` theorem for both widths
and both signs of zero. The host bit-cast adapter relies on the host ABI,
and the exact model uses the GNAT runtime's word/big-integer conversions.

As a separate exhaustive execution check, Cox and Żmij matched libstdc++ for
all 2,139,095,040 nonnegative finite binary32 encodings, and Cox parsed every
one of its images back to the original bits. Binary64 coverage is sampled.
The [comparison notes](comparison/README.md) describe the certificates,
upstream variants and test populations.

The Linux benchmark times conversion inside Ada on 4,096 reproducible finite
encodings per width. It reports first-call latency, corpus construction time,
steady-state calls per second a separate process launch/elaboration/exit measurement, and the high-water RSS from
`/proc/self/status`. RSS includes the Ada runtime and the sample corpus.

# libsais bindings

Offer a build-time choice between the proved SPARK implementation and an
optional C backend using libsais. Both builds would expose the same Ada types,
operations, and contracts. Keep SPARK as the default. A separate public binding
would make sense if callers need libsais-specific features such as reusable
contexts, OpenMP, or its non-cyclic BWT format.

## Start with ordinary suffix arrays

The private `Fast.Construct` function already has the contract needed by both
builds. For an ordinary string, the C backend can pass the bytes and length to
`libsais`, check its return status, and convert each zero-based suffix offset
to a one-based Ada position. Both builds must return `[6, 4, 2, 1, 5, 3]` for
`Suffix_Array ("banana")`. Handle empty input in Ada and define how the binding
reports a C allocation failure before exposing the build option.
[Construction interface](../src/induced/bwt_induced-suffixes-fast.ads) ·
[libsais 2.12.3 C API](https://github.com/IlyaGrebnov/libsais/blob/v2.12.3/include/libsais.h)

Client proofs could use the same postcondition in either build. The SPARK body
proves that the result is a permutation in suffix order. With the C backend,
that guarantee depends on the imported routine satisfying its declared
contract. The Ada adapter can check offset ranges before conversion, but range
checks alone establish neither permutation nor ordering.
[Public array contracts](../src/induced/bwt_induced-suffixes.ads)

## Other operations

| Operation | Proposed handling |
| --- | --- |
| Generalized suffix array | Start with the SPARK path. Ada accepts all 256 data bytes and uses a separate boundary mask. Marked positions contribute empty suffixes, with ties resolved in document order. The byte-oriented `libsais_gsa` requires zero separators and a final zero. Version 2.12.3 also rejected two consecutive zeros representing two empty documents. For a compatible C path, reuse the existing encoding with distinct ordered end markers below all data symbols, then sort the scratch array with `libsais_int`. |
| Permuted LCP | Ordinary `libsais_plcp` can consume the converted zero-based suffix array. Prefix lengths need no index adjustment. Keep the SPARK implementation for boundary masks so comparisons stop at document ends. |
| LCP | Keep the SPARK gather. Its contract accepts any length array and compatible permutation, and the operation is already a single pass. |
| Bijective BWT and sorted rotation tables | Keep the SPARK implementations. libsais provides no direct counterparts. |

## Classical BWT compatibility

The Ada contract specifies a **cyclic** transform. It sorts rotations, emits
their last column, and identifies the original row. Its deterministic tie rule
places the earlier starting position first. The corresponding libsais entry
points are `libsais_bwt_cyclic` and `libsais_unbwt_cyclic`, introduced in
2.12.0. The ordinary `libsais_bwt` uses a different format and produces
`annbaa` for `banana`. That discrepancy gives no reason to change the Ada
contract. [Ada BWT specification](../src/core/bwt.ads) ·
[Round-trip theorem](../src/core/bwt-theorems.ads) ·
[Upstream release notes](https://github.com/IlyaGrebnov/libsais/blob/v2.12.3/README.md#changes)

The cyclic encoder probes below used libsais 2.12.3. Both primary columns use
one-based row numbers for comparison.

| Input | Last column in both formats | Ada primary | libsais cyclic primary + 1 |
| --- | --- | ---: | ---: |
| `banana` | `nnbaaa` | 4 | 4 |
| `bab` | `bba` | 2 | 2 |
| `abab` | `bbaa` | 1 | 2 |

For `abab`, the first two sorted rotations both read `abab`. Either row
decodes to the input, but only row 1 satisfies the Ada encoder contract. A C
encoder adapter must select the first equal row and preserve primary 0 for
empty input. For decoding, the Ada contract specifies the LF walk for *every*
last column and in-range primary. Cross-decoding encoder outputs is a useful
test, but covers only part of that domain.

## Evaluation

1. Prototype a GPR backend choice for ordinary suffix-array construction.
   Run the same client tests against both builds, including empty inputs,
   embedded zeros, and all byte values.
2. Benchmark the public Ada call on representative inputs, including buffer
   allocation and index conversion. Use those measurements to decide whether
   extending the binding to generalized arrays or PLCP pays off.
3. Evaluate cyclic BWT separately. Compare exact columns and primary indices
   for primitive and periodic strings, and check the decoder over arbitrary
   small columns and valid primary indices before substituting the C routines.

Rust offers precedents for both design choices. The `flate2` crate exposes a
common compression API over build-selected Rust and C backends. The Rust
`libsais` crate demonstrates how a typed wrapper can carry a constructed suffix
array into PLCP construction. In SPARK the existing `Is_Suffix_Array`
precondition expresses that relationship directly.
[flate2 backend selection](https://docs.rs/flate2/latest/flate2/) ·
[Rust libsais API](https://docs.rs/libsais/latest/libsais/)

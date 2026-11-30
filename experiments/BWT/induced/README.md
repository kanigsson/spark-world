# Circular induced-sorting trial

`BWT_Induced.Encode` is an experimental bijective encoder written in SPARK.
It is separate from the proved API in `src/`: the public encoders still use
prefix doubling. Classical encoding is not implemented by this trial.

The algorithm follows Bannai, Kärkkäinen, Köppl and Piątkowski's
[linear-time BBWT construction](https://arxiv.org/abs/1911.06985), adapted
from Piątkowski's MIT-licensed implementation. [LICENSE.bbwt](LICENSE.bbwt)
contains the original notice and the reference revision.

## Algorithm

1. Compute Duval's factorization, storing factor ends at their starts.
2. Classify positions within each factor as L or S. An LMS position is an
   S position preceded by an L position, with factor starts also marked.
3. Seed the buckets with LMS positions and induce L positions from left to
   right, then S positions from right to left.
4. Name the LMS substrings. If names repeat, sort their reduced string
   recursively, preserving the factor boundaries inherited from this level.
5. Seed the buckets with the recursively sorted LMS positions and induce
   again to obtain the complete circular order.
6. Gather the preceding letter, wrapping at each original factor boundary.

Constant factors, including those created by recursive reduction, are
injected separately at bucket heads. They are omitted from the recursive
problem. At most half the positions remain at the next level. The runtime
test build asserts this reduction, the reduced length, and the final index
ranges. These checks supplement the output comparisons; they are not proofs.

The outer instantiation sorts input bytes directly; recursive instantiations
sort integer names. Packed flags hold types and factor starts. This matters:
the initial trial's integer copy of the input and random factor-end reads
made it much slower on ordinary text. There is no foreign-code dependency
in the encoder. The optional benchmark uses the external C++ implementation
only for comparison.

## Running

From the BWT directory, using the same toolchain as the existing encoder:

```sh
make test-induced
make bench-induced > obj/induced-results.csv
make prove-induced
```

`test-induced` enables assertions and runtime checks in the prototype. It
compares 67,291 inputs with the proved doubling encoder and checks their
round trips: exhaustive ternary words through length 9, binary words through
length 14, 5,000 seeded random cases, and a published example. The ternary
alphabet includes bytes 0, 128 and 255.

Additional binary files can be checked with
`make test-induced INDUCED_TEST_FILES="path/to/file ..."`; the target lifts
the stack limit for large blocks. These comparisons run with the prototype's
runtime checks and structural assertions enabled, unlike the timing build.

`bench-induced` builds both Ada encoders in production mode, builds the pinned
C++ BBWT reference, and compares all cached 1 MiB and 4 MiB corpus prefixes.
It rotates run order, pins one CPU, lifts the stack limit and records the
minimum of three calls, excluding I/O. Both columns must match the prototype
exactly; both inverses must decode it to the input. Set
`CORPORA_SIZES=1048576` for a shorter run. The raw CSV records hashes, times,
doubling/induced speedup and induced/reference elapsed-time ratio.

## Proof boundary

**This is not a proved replacement for `BWT.Bijective_Encode`.** Its public
postcondition states the result's bounds only. No claim of equality with
`Is_Bijective_BWT`, nor of proven absence of runtime errors, is made.

`make prove-induced` analyzes the whole prototype unit, including both generic
instances, with unproved checks treated as errors. It currently fails. The
remaining work includes initialization, bucket/index bounds and termination,
followed by the functional sorting proof. No check is suppressed or assumed.
The 2026-11-30 run with GNATprove FSF 16.1.0, level 2 and a 5-second budget
leaves 211 checks open: 193 runtime checks, eight structural assertions, six
initialization checks and four termination checks. Every prototype entity is
in SPARK; these are proof failures, not a foreign-code or SPARK-mode escape.
The existing `make prove` target covers the unchanged core project in `src/`;
its theorem receipt does not apply to this separate prototype.

A proof should establish these interfaces before connecting the public API:

- The boundary representation agrees with the Lyndon factorization.
- L/S classification and bucket induction preserve the required order and
  contain each position exactly once.
- Naming and recursive reduction preserve the infinite-word order, including
  constant reduced factors and repeated original factors.
- Emission matches the specified last column. Equal rotations can have
  different internal position order; either prove the existing `Later_First`
  tie contract or prove that those ties do not affect the emitted bytes.

The experiment tests the performance case for that proof work. See the parent
[README](../README.md) for the measured comparison.

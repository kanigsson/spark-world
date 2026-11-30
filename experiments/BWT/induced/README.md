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
problem. At most half the positions remain at the next level. The
contract-test build asserts this reduction, the reduced length, and the
final index ranges. These checks supplement the output comparisons; they
are not proofs.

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
make test-induced-contracts
make bench-induced > obj/induced-results.csv
make prove-induced
```

`test-induced` enables runtime checks and erases ghost proofs, as in the core.
It compares 67,291 inputs with the proved doubling encoder and checks their
round trips: exhaustive ternary words through length 9, binary words through
length 14, 5,000 seeded random cases, and a published example. The ternary
alphabet includes bytes 0, 128 and 255.

Additional binary files can be checked with
`make test-induced INDUCED_TEST_FILES="path/to/file ..."`; the target lifts
the stack limit for large blocks. These comparisons run with the prototype's
runtime checks enabled, unlike the timing build.

`test-induced-contracts` executes assertions and the full ghost contracts on
a deliberately small corpus. Its exhaustive bounds are ternary length 3 and
binary length 4, with additional cases for repeated names and factor boundaries.
The ghost specification and lemmas are expensive to execute; this target is a
runtime cross-check of the contracts, not a substitute for proof.

`bench-induced` builds both Ada encoders in production mode, builds the pinned
C++ BBWT reference, and compares all cached 1 MiB and 4 MiB corpus prefixes.
It rotates run order, pins one CPU, lifts the stack limit and records the
minimum of three calls, excluding I/O. Both columns must match the prototype
exactly; both inverses must decode it to the input. Set
`CORPORA_SIZES=1048576` for a shorter run. The raw CSV records hashes, times,
doubling/induced speedup and induced/reference elapsed-time ratio.

## Proof boundary

**This is not a proved replacement for `BWT.Bijective_Encode`.** The public
postcondition now states `BWT.Is_Bijective_BWT (S, Encode'Result)`, and the
sorter must return a permutation in periodic-word order with `Later_First`
ties. Those obligations are present but not all discharged.

The 2026-12-01 proof attempt separates three stages:

- `BWT_Induced.Factors`: the compact Duval factor ends agree with
  `BWT.Bijective.Factor_Rotations`. This is proved using the existing
  finite-word factorization lemmas; the full rotation table is ghost only.
- `Classify`: both generic instances prove the structural contract for
  starts, special markers and bounded LMS-substring lengths. This does not
  yet establish that L/S induction produces the periodic-word order.
- `BWT_Induced.Emission`: permutation conversion, order transfer and the
  preceding-letter calculation are proved. An explicit assertion identifying
  the internal factor table with the public `Lyndon_Factors` model remains
  open: that wrapper's body is unavailable here, and its public contract only
  exposes the cyclic characterization. The emission proof is therefore
  incomplete too.

The main unproved contract is `Sort_Bytes`'s `Emission.Ordered` postcondition.
`Encode` can discharge its own postcondition using the sorter and emission
contracts; that is a **conditional caller result**, not a proof of the encoder.
The remaining sorter work covers bucket occupancy and bounds, uniqueness of
positions, LMS compaction and the half-size bound, and preservation of the
infinite-word order through naming and recursive reduction. The private
numeric sorter still needs a semantic contract for the ordering of inherited
cycles; boundary shape alone is insufficient. The recursive
variant uses length followed by a phase distinguishing the wrapper from the
generic sorter; its decrease still depends on unproved compaction facts.

`make prove-induced` first runs the core's `make prove`, including its `-U`
coverage and established 20-second/CVC5+Z3+Alt-Ergo settings. It then explicitly
names **every prototype library source**, including uncalled and spec-only units,
with `-u`, 5 seconds and CVC5/Z3. Both runs use FSF 16.1.0 at level 2. Thus a
successful caller cannot hide an unproved helper body. Unproved checks remain
errors. No check is suppressed or assumed, and all prototype entities are in
SPARK. The separate core receipt does not prove this prototype.

The final 2026-12-01 run leaves **92 checks open**: 72 runtime checks,
10 assertions, six functional-contract checks and four initialization checks.
The factors unit proves all 179 prover checks, and each classifier instance
proves all 95. Emission retains three open checks for model identity and row
membership. The core independently proves all 10,873 checks; the native
suite passes 67,296 cases with five large files, and the contract suite passes
73 cases.

The original 2026-11-30 prototype had 211 open checks and no functional
contract. These counts do not measure the fraction of a functional proof:
modular contracts and invariants change the obligation set, and the central
sorting theorem remains open.

The experiment tests the performance case for that proof work. See the parent
[README](../README.md) for the measured comparison.

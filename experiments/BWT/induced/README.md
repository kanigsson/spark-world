# Circular induced-sorting trial

`BWT_Induced.Encode` is an experimental bijective encoder written in SPARK.
It is separate from the API in `src/`: the public encoders still use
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

Singleton factors, including those created by recursive reduction, are
injected separately at bucket heads. They are omitted from the recursive
problem. At most half the positions remain at the next level. The
proof establishes this reduction, the reduced length and the final index
ranges. The contract-test build also executes these assertions on small inputs.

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

## Functional proof

`BWT_Induced.Encode` proves its complete postcondition:
`BWT.Is_Bijective_BWT (S, Encode'Result)`, for every supported input. The
proof covers runtime safety, termination and the functional result, for
both the byte sorter and the recursive integer sorter. It uses native
SPARK throughout, with no assumptions, suppressed checks or external proof
bridge. The public encoders in `src/` continue to use prefix doubling.

The proof follows the actual induced-sorting implementation:

- `Factors` connects compact Duval boundaries with the original Lyndon
  factorization. `Cycles` supplies the periodic-word order and `Later_First`
  tie rule for either alphabet. Its generic periodicity proof uses the core's
  native Fine–Wilf theorem through equality-preserving binary projections.
- Classification proves the S/L types, singleton factors and exact spans
  between retained positions. `Path_Lengths` and `Spans` track these spans
  through the induction passes.
- Bucket, occupancy and source-position invariants establish safe insertion,
  exclusion of duplicate active rows, complete coverage and permutation.
  Ordering invariants use the source positions visited by the L and S scans.
  The first pass sorts finite typed LMS keys; the final pass sorts complete
  periodic rotations. Both passes execute the same native induction loops.
- `Keys` compares symbols together with their L/S phase, including the next
  LMS endpoint. Valid slices cannot be proper prefixes of one another.
  A reversed periodic comparison forces equal finite slices; equality of
  endpoints in finite-key order forces equality throughout that interval.
  Together with `Naming`'s adjacent group boundaries, this proves that a
  smaller name means a strictly smaller original periodic rotation.
- `Packing` constructs the reduced text and inherited factor boundaries.
  `Expansion` proves that traversing one named block reaches the next
  retained rotation, including wraparound. It transfers strict comparisons
  by removing equal blocks, and transfers periodic equality by advancing
  through equal blocks one character at a time. These give comparison
  equivalence, including later-first ties. Original rotation minimality and
  nonincreasing factor order then prove the reduced Lyndon factorization.
- Compaction halves the problem size. The recursive call therefore terminates
  and meets its semantic precondition. `Restoration` lifts its ordered
  permutation to original positions; `Sorted_Seeding` places those positions
  while preserving their order. The final induction produces the complete
  ordered permutation.
- `Emission` gathers the preceding letters and identifies the internal factor
  table with the public specification, using the core's finite/cyclic Lyndon
  equivalence and factorization uniqueness. This closes the encoder's full
  functional postcondition.

`make prove-induced` first runs the core with `-U` and its established
20-second/CVC5+Z3+Alt-Ergo settings. It then explicitly names every prototype
library source, including uncalled helpers, with `-u`, 5 seconds and CVC5/Z3.
Both runs use GNATprove FSF 16.1.0 at level 2. Generic templates are checked
through their byte and integer instantiations; all those instances are included.
Unproved checks remain errors. The core receipt alone is not a receipt for the
induced implementation.

Validation on 2026-12-01: the combined target proves all **10,944 core checks
and 15,458 induced checks**, with none open and no assumptions, justified
checks or skipped proof/flow entities. All analysed entities are in SPARK.
There are 22 ineffective-assignment flow warnings for unused initial values
and outputs; none is suppressed. Native tests pass 67,296 encodings and round
trips, including five 4 MiB files; executable-contract tests pass 73 cases.
These are incremental source rechecks, not from-scratch proof timings.

The initial 2026-11-30 prototype had 211 open checks and no functional
contract. The native proof now closes the sorting theorem and all its
dependencies; component receipts and output comparisons alone were not enough.

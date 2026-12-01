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

The 2026-12-01 follow-up proves these components:

- `BWT_Induced.Factors`: the compact Duval ends agree with the core factor
  table. A ghost constructor reconstructs a coherent rotation table from
  boundaries, and a uniqueness lemma identifies any such reconstruction.
- `BWT_Induced.Cycles`: byte and integer alphabets share a periodic-word
  model with the same `Later_First` tie order. Order, counting and periodicity
  lemmas prove in both instances. Equality-preserving binary projections
  carry the core's Fine–Wilf theorem to the numeric alphabet, entirely in
  ghost SPARK. `Byte_Cycle_Proofs` connects the byte instance to the core model.
- `Classify`: the computed S/L flags agree with adjacent cyclic-rotation
  order, and the comparison is strict at every non-singleton position.
  Special factors are exactly singletons. LMS lengths are bounded,
  and each retained LMS position has an unused position immediately after it.
- `Count_Buckets`: every boundary is one plus the number of input symbols
  below that bucket's symbol; the final boundary is the input length plus one.
- `Seed_Unsorted`: every marked LMS position is placed exactly once in a
  valid bucket slot, and all other slots remain empty. Distinct seeds have
  distinct slots; the result is a partial permutation.
- `Induce_L`: given the classifier and seeding contracts, every head insertion
  has a free slot, preserves the seeds and partial permutation, and puts an L
  predecessor strictly ahead of its source. Recorded source positions exclude
  duplicate insertion. The completed scan contains every L row and singleton;
  the ghost occupancy state also records their exact bucket-prefix counts.
  `Placement` proves the disjoint-count and slot arguments for both alphabets.
- `Compact_LMS`: given a permutation, compaction preserves relative order,
  retains every marked position exactly once, and halves the length.
  `Positions.Half_Bound` proves the counting argument by pairing each retained
  LMS position with its distinct unmarked successor. Supplying the permutation
  from induction is still an unproved precondition at the call.
- `BWT_Induced.Emission`: the complete emission contract now proves. The new
  core `Factorizations.Spec_Form_Converse` derives finite Lyndon factors from
  cyclic minimality. Finite-factor uniqueness then identifies the internal
  and public factor tables, closing the former model-identity gap.

The generic `Sort` body still has an unproved functional postcondition.
Both its byte and integer instances require a nonincreasing Lyndon
factorization, not just structurally valid boundaries, and promise a
permutation in periodic-word order. The wrappers prove using those contracts;
this is a **conditional caller result**, not a proof of the encoder.

The remaining work covers S-pass occupancy, cursor bounds and uniqueness,
establishing the permutation precondition of compaction, LMS
naming, preservation of the Lyndon factorization through reduction, and
preservation of periodic order through recursion and final induction.
The recursive variant's dependency is not closed merely by proving the
compaction body: its permutation precondition must also be established.

The generic model proves that L rotations precede S rotations within each
symbol bucket, and that singleton cycles precede strict S rotations.
`Induce_Order` proves that predecessor induction preserves the full periodic
key, including later-first ties at factor wraps. Equal periodic rows agree
on whether they wrap, and the reverse scan of singleton factors is ordered.
These order lemmas still need to be connected to ordering invariants in the
induction passes. The L-pass occupancy and coverage proof does not establish
periodic order. The S pass needs a different occupancy model because old LMS
seed copies can coexist temporarily with newly placed S rows.

`make prove-induced` first runs the core's `make prove`, including its `-U`
coverage and established 20-second/CVC5+Z3+Alt-Ergo settings. It then explicitly
names **every prototype library source**, including uncalled and spec-only units,
with `-u`, 5 seconds and CVC5/Z3. Both runs use FSF 16.1.0 at level 2. Thus a
successful caller cannot hide an unproved helper body. Unproved checks remain
errors. No check is suppressed or assumed, and all prototype entities are in
SPARK. The separate core receipt does not prove this prototype.

The latest 2026-12-01 run leaves **58 checks open**: 40 runtime checks,
6 assertions, 8 contract checks and 4 initialization checks, all in
the generic sorter bodies outside the L pass. The complete core recheck proves
all 10,944 checks. The final prototype run explicitly covers every source,
including the new placement helpers and both actual alphabet instances. The
L pass and all its helpers prove; the initial classifier and seeding, conditional
compaction, cyclic model and emission proofs remain closed. The final call to
L induction still needs its caller to establish the reconstructed seed state.
The initial seeding call establishes that state.

Flow reports 18 warnings about ineffective cursor/ghost-state assignments,
including initial ghost values and final helper outputs. These are separate
from unproved checks; none is suppressed. The native suite passes 67,296 differential encodings and
round trips, including five 4 MiB files, and the executable-contract suite passes
73 cases. Formatting passes. These are incremental proof rechecks with the
current sources, not a new from-scratch proof timing. No new performance
comparison was run for this proof follow-up.

The preceding partial-proof commit `b9108df` left 92 checks open, including
three in emission, and proved only the classifier's structural contract.

The original 2026-11-30 prototype had 211 open checks and no functional
contract. These counts do not measure the fraction of a functional proof:
modular contracts and invariants change the obligation set, and the central
sorting theorem remains open.

The experiment tests the performance case for that proof work. See the parent
[README](../README.md) for the measured comparison.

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
- `Induce_S`: the tail model distinguishes active rows from old seed copies.
  Each tail insertion has room and preserves active rows; an S predecessor
  is placed strictly before its processed source. Source locations exclude
  repeated insertion. Closure under processed successors gives complete
  coverage, and a ghost inverse-map argument turns that coverage into a
  permutation. These contracts and all nested helpers prove in both alphabets.
- `Compact_LMS`: given a permutation, compaction preserves relative order,
  retains every marked position exactly once, and halves the length.
  `Positions.Half_Bound` proves the counting argument by pairing each retained
  LMS position with its distinct unmarked successor. The proved L/S passes now
  supply the permutation at the first compaction call, closing that dependency
  of the reduction bound.
- `Name_LMS`: names remain positive exactly at the retained positions, are
  bounded by the number of rows, and are monotone in compacted order. Equal
  names imply equal raw blocks. The first name is one; each subsequent name
  increases by exactly one when its block differs from the preceding block.
  Ghost representatives and equality lemmas supply the group argument.
- `Build_Reduced`: every reduced symbol and position is initialized, symbols
  are within the reduced alphabet, and positions map selection ordinals back
  to original positions in increasing order. The output ends have a valid
  boundary shape and mark the first output and retained factor starts. `Selection.Prefix_Count`
  connects the compacted set to the number of writes; `Factors.Close_Partition`
  proves each boundary update. This establishes shape, not Lyndon minimality.
- `BWT_Induced.Emission`: the complete emission contract now proves. The new
  core `Factorizations.Spec_Form_Converse` derives finite Lyndon factors from
  cyclic minimality. Finite-factor uniqueness then identifies the internal
  and public factor tables, closing the former model-identity gap.

The generic `Sort` body still has an unproved functional postcondition.
Both its byte and integer instances require a nonincreasing Lyndon
factorization, not just structurally valid boundaries, and promise a
permutation in periodic-word order. The wrappers prove using those contracts;
this is a **conditional caller result**, not a proof of the encoder.

The remaining work covers preservation of the Lyndon factorization through
reduction, restoring the recursively ordered positions, final seed
reconstruction, and periodic ordering through recursion and both induction
passes. The raw-block naming contract still needs the preliminary finite LMS
order argument to establish strict periodic order between different names. The first compaction call now establishes its precondition;
the reduction bound follows from proved induction and compaction. The semantic
precondition of the recursive call is still open.

The generic model proves that L rotations precede S rotations within each
symbol bucket, and that singleton cycles precede strict S rotations.
`Induce_Order` proves that predecessor induction preserves the full periodic
key, including later-first ties at factor wraps. Equal periodic rows agree
on whether they wrap, and the reverse scan of singleton factors is ordered.
These order lemmas still need to be connected to ordering invariants in the
induction passes. The L/S occupancy and coverage proofs establish a permutation,
not periodic order. The S-pass model permits old LMS seed copies to coexist
temporarily with newly placed S rows, while protecting every active slot.

`make prove-induced` first runs the core's `make prove`, including its `-U`
coverage and established 20-second/CVC5+Z3+Alt-Ergo settings. It then explicitly
names **every prototype library source**, including uncalled and spec-only units,
with `-u`, 5 seconds and CVC5/Z3. Both runs use FSF 16.1.0 at level 2. Thus a
successful caller cannot hide an unproved helper body. Unproved checks remain
errors. No check is suppressed or assumed, and all prototype entities are in
SPARK. The separate core receipt does not prove this prototype.

The latest 2026-12-01 run leaves **18 checks open**: 8 runtime checks,
2 loop-invariant checks and 8 contract checks, all in the generic sorter bodies.
The runtime checks concern final seeding; the loop-invariant and an additional
caller-precondition check concern restoring recursive results. The generic
sorter postconditions and recursive factorization preconditions remain open.
No initialization or overflow checks remain open. The final prototype run
explicitly covers every source, including unused helpers and both actual
alphabet instances. Naming and its helpers prove 298 checks per alphabet;
`Build_Reduced` proves 104 per alphabet. `Selection` proves all 146 checks.
The induction, classifier, initial seeding, compaction, cyclic model and emission
proofs remain closed.

The core is unchanged since its preceding complete 10,944-check receipt.
This follow-up reran the complete prototype target with `-o prove`, explicitly
skipping that unchanged core dependency; it is not a new combined core receipt.

Flow reports 18 ineffective-assignment warnings for initial ghost values and
unused cursor/ghost outputs. These are separate from unproved checks; none is
suppressed. Native tests pass 67,296 differential encodings and round trips,
including five 4 MiB files, and executable-contract tests pass 73 cases.
Formatting passes. These are incremental rechecks, not from-scratch proof
timings. No new performance comparison was run for this proof follow-up.

The preceding partial-proof commit `b9108df` left 92 checks open, including
three in emission, and proved only the classifier's structural contract.

The original 2026-11-30 prototype had 211 open checks and no functional
contract. These counts do not measure the fraction of a functional proof:
modular contracts and invariants change the obligation set, and the central
sorting theorem remains open.

The experiment tests the performance case for that proof work. See the parent
[README](../README.md) for the measured comparison.

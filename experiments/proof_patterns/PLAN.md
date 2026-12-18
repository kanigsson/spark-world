# Proof patterns plan

The [investigation tracker](#investigation-tracker) lists open questions.
The [proof guide](../../docs/PROOF_GUIDE.md) collects advice supported by
the completed studies below.

## 1. Compare contracts across a package boundary

[Results and replay](API.md) cover seven clients across five installations.

- [x] Give a private bounded vector a one-based string model. Prove the
  implementation and equivalence of the functional and relational descriptions
  of a push, including empty vectors and the last free slot.
- [x] Prove clients for composition, last element, prefix preservation,
  repeated append, cancellation, equality of two constructions and filtering.
  Keep the clients independent of the private representation.
- [x] Replay functional, predicate and enriched functional contracts. Change
  only the postcondition of Push in scratch. Run identical native checks with
  assertions enabled. Report where each formulation needs guidance.
- [x] Record tool versions, budgets, results and links to the executable
  examples. Keep negative results and ties.

## 2. Expand the small examples

See [witnesses](README.md#keep-a-witness) and
[bitmap accounting](README.md#account-for-a-single-bit).

- [x] Add paired examples of supplying an explicit witness.
- [x] Add paired examples of tracking a changing quantity with ghost state.
- [x] Check each controlled removal in the release comparison and describe
  exactly what remains open.

## 3. Delta aggregates and pointwise updates

[Replace results and replay](REPLACE.md) cover the five clients, including
the additional range-fill loop. The implementation is in a child of
`Vectors` so the original Push proof keeps its original inputs.

- [x] Add `Replace (V, I, X)` to [Vectors.Updates](api/vectors-updates.ads) for a valid
  position. Compare a delta aggregate on the model with unchanged length
  and a pointwise expression over all old indices. Prove their equivalence
  for one-based strings, including singleton and full models.
- [x] Add clients to [Update_Clients](api/update_clients.ads) that read the new value,
  preserve a different position, overwrite the same index twice and swap
  two positions. Check the case of equal swap indices explicitly.
- [x] Fix the functional Push contract for this comparison. Add the two
  Replace variants to [alternatives.py](alternatives.py), coverage checks
  to [replay.py](replay.py) and native cases to
  [check_updates.adb](tests/check_updates.adb). Keep the original Push
  study reproducible.
- [x] Run `make test flow prove` and `make replay`. Separate producer and
  client failures, count extra assertions or lemmas needed to close them,
  and use one worker for timing. Publish results even if the variants tie.

## 4. Range copy and observer-only contracts

[Copy results and replay](COPY.md) cover a shifted input, a null range
and a source ending at `Positive'Last`. The observer-only interface hides
the private part from proof. [Copy_Models](api/copy_models.ads) proves
the link between the two views independently.

- [x] Use `Fill` as a starting point for a range-copy client. Keep the
  public `Replace` contract fixed and compare model indexing with calls to
  `Element` in the same loop invariant. Read back a copied position and
  preserve an arbitrary outside position. Include a source slice whose
  lower bound differs from the destination.
- [x] Then vary what the provider exposes. Compare clients given model
  equality with clients given only length and element observations. Keep
  the observer-to-model proof separate so that the observer-only study
  cannot silently use the whole model.

## 5. Reversal and equality

[Reverse results and replay](REVERSE.md) cover symmetric swaps and
reverse traversal with Push. Both final goals prove directly. The
position of the conditional in the swap invariant mattered more.

- [x] Compare two implementations of reverse on the same vector. One
  swaps symmetric positions in place. The other builds a fresh vector
  by pushing elements in reverse order. Include empty, singleton, odd,
  even and full vectors with repeated values.
- [x] Compare model equality and pointwise equality as the final client
  goal. Keep both implementations and their contracts fixed. Prove that
  the two goals are equivalent under the shared one-based model. Record
  whether the client needs an explicit extensionality lemma.

## 6. Sorted vectors

[Sorted vector results and replay](SORTED.md) compare a type invariant
with preconditions and postconditions on both updates. The additional
client experiment drops the input order premise from both callers.

- [x] Insert into and delete from a sorted bounded vector. Specify the
  resulting sequence independently of the sortedness guarantee. Test
  duplicate values, both ends, an empty input and a full result.
- [x] Compare a private type invariant with sortedness at operation
  boundaries. Keep the updates and client fixed. Check what a client
  can establish about neighboring elements after inserting and deleting,
  and where each version must reestablish sortedness.

## Timing on an idle host

- [x] Repeat the [Copy](COPY.md#timing-and-machine-load) timings and
  measure [Reverse](REVERSE.md#proof-time) and
  [Sorted vectors](SORTED.md#proof-time). Check for competing jobs
  before starting and monitor load throughout. Use one installation
  and one worker at a time.

## 7. Capacity and explicit failure

[Bounded append](CAPACITY.md) compares both client protocols and the
two equivalent specifications of Try_Push.

- [x] Compare a capacity precondition with an explicit success flag on
  a bounded append. Prove equal results when there is room and unchanged
  contents on failure. Keep the successful update identical.
- [x] Have both clients fill the last slot and try once more. Guard the
  call in the precondition version. In the other version prove that the
  retry reports failure. Check the empty and initially full cases.

## 8. Recursive expressions and step lemmas

[Prefix results](PREFIX.md) cover the count from a saved position and
the maximum from the start of an array.

- [x] Keep the executable loops and their invariants fixed. Add proved
  step lemmas, then hide the recursive definitions locally in each loop.
- [x] Remove the lemmas and the base call separately in scratch. Record
  where initialization, preservation and the empty path need guidance.

## 9. Direct equality and uniqueness

[Sorted permutations](PERMUTATIONS.md) covers selection sort, bubble
sort and the induction that strips matching maximum elements.

- [x] Show that two sorted outputs with the same multiplicity of every
  value coincide. Compare direct equality with a proved uniqueness lemma.
- [x] Use two sorting clients with the same input. Include empty,
  singleton, duplicate-heavy and already sorted sequences. Check that
  weakening sortedness or multiplicity loses the intended guarantee.

## 10. Generalizing a suffix invariant

- [x] [Count and locate matches](README.md#move-the-start-of-the-suffix)
  from an arbitrary start. Compare the result at the requested start
  with the same property at every current loop index. Test every
  suffix of every binary string up to length eight, shifted to start
  at 41, and exercise indices near `Positive'Last`.

## 11. Intermediate state in overlapping writes

- [x] [Paint and shift](README.md#compose-overlapping-writes) overlapping
  ranges. Keep both updates and their contracts fixed. Remove the
  snapshot and intermediate assertion. Repeat with the original
  Frames unit to isolate the call to Fill.

## 12. Direct and negated quantifiers

- [x] Compare universal absence with a negated existential in
  [first and last searches](README.md#exclude-earlier-or-later-matches).
  Check repeated matches, no match and empty strings.

## Follow-up experiments

- [x] [Time all 22 examples](README.md#proof-time-for-all-22-examples)
  with one installation and `make replay-guidance WORKERS=1 REPS=4`.
  Monitor CPU activity throughout. Record open checks separately and
  time the four new pairs in isolation.

Use one change at a time. Prove equal meanings on a stated domain before
comparing proof costs. For each small pattern choose two uses, identify
the obligation before running the alternative and keep the checked-in
version fully proved.

## Investigation tracker

Start with the observer and conditional experiments together. The
reversal pilot varied the invariant but always kept the same Swap contract.
The sorting refinement can proceed independently.

| Question | What we have | Next result to obtain |
| --- | --- | --- |
| [Does matching the callee's observer help?](#observer-choice) | Repeated Fill and Copy results | Change the callee alone and see whether the preference reverses |
| [Where should a conditional go?](#conditional-indices) | One exploratory reversal run per cell and installation | Repeat it and isolate the failing verification condition |
| [Which indices should a helper expose?](#sliding-slices) | Two caller failures with local indices | Test explicit transport of the property |
| [When is a recursive step needed?](#recursive-counts) | Direct prefix proofs and one paired recurrence control | Identify which equations the induction needs |
| [What happens to Old in aggregates?](#aggregate-translation) | Two minimized translation failures | Establish the affected forms and test a fix |
| [What makes a sorted result unique?](#stable-sorting) | Character proof and a record counterexample | Prove separate guarantees for ordinary and stable sorting |

For each completed item, link the result here and update the guide,
including ties and counterexamples. Keep tool failures separate from
unproved checks. Follow the [replay protocol](README.md#replay) and record
the source revision, installations, solver budgets and exact obligations.

### Observer choice

- [x] [Fill](REPLACE.md#where-the-difference-appeared) and
  [Copy](COPY.md#proof-results-on-2026-12-17) both benefited from indexing
  the model after a delta update with Z3 alone. Both call the same Replace.
- [ ] Start with the [Replace commands](REPLACE.md#replay) on FSF 16.2.0,
  where the difference appeared. Keep the delta version as a baseline.
  In scratch, give Replace two **pointwise** contracts with identical
  length guarantees and quantifier bounds. Change only the reads between
  `Element (V, K)` and `Model (V) (K)`, including old values. Prove the
  contracts equivalent for valid positions.
- [ ] Cross those two contracts with the two Fill invariants. Fix the
  loop, client postcondition and budget. Record initialization, preservation,
  postcondition and index or precondition checks separately. Repeat on Copy.
  If one read wins under both contracts, matching alone cannot explain it.
- [ ] Test the same prediction with [Swap](api/update_clients.ads) and
  In_Place below. Try a proved equality between the two reads at a valid
  index as a separate control. Check a second codebase before recommending
  this as a general rule.

### Conditional indices

- [x] [In_Place pilot](REVERSE.md#what-mattered-inside-the-swap-loop)
  crossed two observers with two positions for the conditional.
- [ ] Make the four variants reproducible in scratch. First hold Swap fixed.
  For each observer compare choosing the index with choosing the value.
  Prove equivalence under the loop bounds, including validity of each
  read. Repeat with the other Swap observer for eight combinations.
- [ ] Run `-u reversals.adb` twice cold per combination and installation,
  first at the API budget, then with Z3 and cvc5 separately. Retain a
  full replay too. Report the unrelated Fill failure separately.
- [ ] For the smallest repeatable difference, save the generated Why3
  task and solver input for the **same** obligation on both sides.
  Compare range hypotheses, observer definitions, conditional splitting
  and quantifier triggers. Test one proposed explanation at a time by
  replaying a single rewrite with the same solver. Repeat at a larger
  budget. If the cause remains unclear, publish the source pair and
  limit the advice to the observed behavior.

### Sliding slices

- [x] With helper-local coordinates the [two helpers](src/sliding.adb)
  proved but their callers lost an existential and a universal result.
- [ ] Keep the local contracts. Prove a separate mapping in each
  direction between `I` and `From + (I - 1)`. Try it first for one
  arbitrary index, then transport the witness or universal property.
  Compare against the [caller-indexed proof](README.md#describe-slid-slices-in-the-callers-indices).
- [ ] Test first and last positions, zero and nonzero gap, and slices
  ending at `Positive'Last`. Check the finding in
  [Fast_Strings.May_Match](../../libs/fast_strings/src/fast_strings.adb).

### Recursive counts

- [x] [Unique](PERMUTATIONS.md#results-on-2026-12-17) lost preservation
  without the paired count equations. The [prefix scans](PREFIX.md)
  proved directly.
- [ ] Leave the equality of the last elements in place. Try neither
  recurrence, either one alone, both separately and both under one
  quantifier. Compare with a proved step lemma. Record preservation
  separately from the cost of proving the additional facts.
- [ ] Reduce the step to two prefixes with equal counts and equal last
  elements. Check if the same difference survives without sorting.
  Inspect the recursive equations in the generated task before attributing
  a failure to missing instantiations.

### Aggregate translation

- [x] Native checks passed and all five installations failed translation
  with an unbound `temp___old` symbol. The two local reproducers are
  `2026-12-17-aggregate-old-length.md` and
  `2026-12-17-iterated-aggregate-old-range.md` in `~/spark-observations/`.
  The first postcondition is `S = String'[1 .. S'Old'Length => X]`
  after filling a one-based string with X. The second is
  `X = String'[for K in X'Old'Range => X (K)]` on a nested null procedure.
- [ ] In a scratch project vary ordinary and iterated aggregates, old
  length and old range, and nested and top-level subprograms independently.
  Compare with an ordinary parameter holding the old model. Use current
  bounds as a control only where the bounds cannot change.
- [ ] Locate the missing binding in the generated Why3 code. Retain both
  minimal cases as regression tests and rerun on a candidate fix. Check
  native execution, translation and proof separately. Include a changing
  model length to catch accidental use of the post-state.

### Stable sorting

- [x] [Unique](PERMUTATIONS.md#what-if-different-elements-compare-equal)
  establishes equality for characters. A two-record example shows where
  the argument stops for key comparisons.
- [ ] Independently compare adjacent and pairwise sortedness for characters.
  Prove the implication by induction and test whether the sorting clients
  need to invoke it explicitly.
- [ ] Sort records with a key and distinct payloads. Prove key order and
  preservation of whole-record multiplicities. Show agreement on keys.
  Run the two-record counterexample against selection and bubble sort.
- [ ] For a fixed input, specify stability by preserving each key's
  subsequence. Prove it for bubble sort and insertion sort, then prove
  exact agreement and idempotence from a shared uniqueness lemma. Test
  all-equal keys, separated ties, repeated identical records and empty
  input. Use input positions as ghost identities when tracking occurrences.
- [ ] Compare the proof effort with ordering by key and original position.
  Prove that erasing the positions gives the same stable result. Keep
  the shared lemma cost separate from each additional algorithm and client.

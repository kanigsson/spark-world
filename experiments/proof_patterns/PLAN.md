# Proof patterns plan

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
- [ ] Compare adjacent and pairwise sortedness in the uniqueness proof.
  Prove the implication by induction and test whether the sorting
  clients need to invoke it explicitly.

Use one change at a time. Prove equal meanings on a stated domain before
comparing proof costs. For each small pattern choose two uses, identify
the obligation before running the alternative and keep the checked-in
version fully proved.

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

## 5. Next comparison

- [ ] Compare two implementations of reverse on the same vector. One
  swaps symmetric positions in place. The other builds a fresh vector
  by pushing elements in reverse order. Include empty, singleton, odd,
  even and full vectors with repeated values.
- [ ] Compare model equality and pointwise equality as the final client
  goal. Keep both implementations and their contracts fixed. Prove that
  the two goals are equivalent under the shared one-based model. Record
  whether the client needs an explicit extensionality lemma.

## 6. Further questions

Use one change at a time. Prove equal meanings on a stated domain before
comparing proof costs. Run the same clients and check both the provider and
the clients, even when the change looks purely local.

| Comparison | Client or proof to try |
| --- | --- |
| Type invariant vs operation contracts | Maintain sorted order through insertion and deletion |
| Precondition vs explicit failure | Fill to capacity and retry, relating successful calls and checking the failure frame separately |
| Recursive expression vs step lemma | Resume a traversal from a saved state |
| Direct equality vs a uniqueness lemma | Show two sorted permutations coincide |
| Goal-shaped vs generalized invariant | Prove a suffix scan from an arbitrary start |
| Explicit intermediate state vs direct reasoning | Compose two overlapping writes |
| Quantifier formulation | Compare direct and negated existential claims on a search with duplicate matches |

For each small pattern choose two uses, identify the obligation before
running the alternative and keep the checked-in version fully proved.

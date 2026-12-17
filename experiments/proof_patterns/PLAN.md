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

## 3. Next experiment on the vector

- [ ] Add `Replace (V, I, X)` to [Vectors](api/vectors.ads) for a valid
  position. Compare a delta aggregate on the model with unchanged length
  and a pointwise expression over all old indices. Prove their equivalence
  for one-based strings, including singleton and full models.
- [ ] Add clients to [Clients](api/clients.ads) that read the new value,
  preserve a different position, overwrite the same index twice and swap
  two positions. Check the case of equal swap indices explicitly.
- [ ] Fix the functional Push contract for this comparison. Add the two
  Replace variants to [alternatives.py](alternatives.py), coverage checks
  to [replay.py](replay.py) and native cases to
  [check_vectors.adb](tests/check_vectors.adb). Keep the original Push
  study reproducible.
- [ ] Run `make test flow prove` and `make replay`. Separate producer and
  client failures, count extra assertions or lemmas needed to close them,
  and use one worker for timing. Publish results even if the variants tie.

## 4. Further questions

Use one change at a time. Prove equal meanings on a stated domain before
comparing proof costs. Run the same clients and check both the provider and
the clients, even when the change looks purely local.

| Comparison | Client or proof to try |
| --- | --- |
| Whole model vs length and element observers | Copy a range, then read inside and outside it |
| Model equality vs pointwise equality | Compare two independent implementations of reverse |
| Type invariant vs operation contracts | Maintain sorted order through insertion and deletion |
| Precondition vs explicit failure | Fill to capacity and retry, relating successful calls and checking the failure frame separately |
| Recursive expression vs step lemma | Resume a traversal from a saved state |
| Direct equality vs a uniqueness lemma | Show two sorted permutations coincide |
| Goal-shaped vs generalized invariant | Prove a suffix scan from an arbitrary start |
| Explicit intermediate state vs direct reasoning | Compose two overlapping writes |
| Quantifier formulation | Compare direct and negated existential claims on a search with duplicate matches |

For each small pattern choose two uses, identify the obligation before
running the alternative and keep the checked-in version fully proved.

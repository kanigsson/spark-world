# A practical guide to SPARK proofs

## [1. Specifying functional correctness](PROOF_SPECIFICATIONS.md)

Suppose we push a character onto a vector and immediately pop it.
Can we prove that we get the original contents back? The answer
depends on what Push promises about the *other* characters.

- [1.1 A function for the result](PROOF_SPECIFICATIONS.md#11-a-function-for-the-result)
- [1.2 A predicate for the same operation](PROOF_SPECIFICATIONS.md#12-a-predicate-for-the-same-operation)
- [1.3 A change at one position](PROOF_SPECIFICATIONS.md#13-a-change-at-one-position)
- [1.4 Equality of two results](PROOF_SPECIFICATIONS.md#14-equality-of-two-results)
- [1.5 A specification that determines a result](PROOF_SPECIFICATIONS.md#15-a-specification-that-determines-a-result)

## [Why two sorts agree](PROOF_SORTING.md)

Selection sort and bubble sort take different routes from `"baca"`
to `"aabc"`. One induction explains why the results must agree and
why sorting an ordered string leaves it unchanged.

## Reference

- [Proof notes](PROOF_NOTES.md) on observers, loop invariants, lemmas
  and removing annotations.
- [Experimental evidence](../experiments/proof_patterns/README.md)
  for the examples, with sources, proof budgets and replay instructions.
- [Interactive measurements](../experiments/proof_frontiers/guidance.html)
  of execution time and proof effort in Fast_Strings.

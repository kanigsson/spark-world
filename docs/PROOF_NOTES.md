# Proof notes

## What should an observer promise?

Both [range-copy clients](../experiments/proof_patterns/COPY.md)
proved with just length and element observations. A model used inside
the implementation can stay private. If callers rely on a property
of every returned value, expose that fact. For example, after hiding
the private part from proof, the [sorted vector](../experiments/proof_patterns/SORTED.md#how-much-does-the-private-part-matter)
needed a public sortedness guarantee on its observer for callers
without an input order premise.

## Why does my loop invariant fail on the next iteration?

A reverse scan from the end of a string to `From` must eventually establish
`Total = Hits (S, From, X)`. Compare these invariants after processing
position `I`.

| Invariant | What we know just before processing `From` on a scan of at least two elements |
| --- | --- |
| `if I = From then Total = Hits (S, From, X)` | No link between the partial count and the string |
| `Total = Hits (S, I, X)` | The count starting at `From + 1`, ready to extend by one element |

Both forms initialized. Only the second proved preservation in the
[count and search examples](../experiments/proof_patterns/README.md#move-the-start-of-the-suffix).

Two other facts often explain a missing induction step.

- **What is still untouched?** A redaction loop needs to know that
  the next character still equals its entry value before deciding
  whether it was a digit. Track the [untouched suffix](../experiments/proof_patterns/README.md#describe-what-the-loop-has-left-untouched)
  alongside the processed prefix.
- **Can the accumulator wrap?** For a byte counting matches, keep
  `Natural (Part) <= I` after processing `I` positions in a block
  of at most 255 bytes. Wraparound
  can break the prefix equation even when the addition itself is legal.
  In [Fast_Strings.Count](../experiments/proof_frontiers/GUIDANCE.md#count-find-and-may_match)
  the inner bound mattered on all five releases. A similar outer
  bound could be removed on all five.

## The update proves. Why does the caller still fail?

Try the terms used by the update contract in the loop invariant.
This is a troubleshooting experiment. We are [testing how far it generalizes](../experiments/proof_patterns/PLAN.md#observer-choice).

In [Fill](../experiments/proof_patterns/REPLACE.md#where-the-difference-appeared),
Replace describes a delta update to the model. Changing the two reads
in the invariant from `Element (V, K)` to `Model (V) (K)`, including
the loop-entry read, closed six failed Z3 trials. The public
postcondition still used Element. Asserting just the newly written
value had already proved, yet left preservation open.

In [reversal](../experiments/proof_patterns/REVERSE.md#what-mattered-inside-the-swap-loop),
Swap describes its effect with Element. Try keeping that observer and
moving a conditional outside the read. For valid indices, compare
`Element (V, (if P then I else J))` with
`(if P then Element (V, I) else Element (V, J))`.
In the pilot the latter version proved on all five installations
and the former on four. Changing the observer as well changed the result
again. The pilot cannot tell us which solver transformation mattered.

## When is a lemma worth writing?

Two sorting algorithms each establish order and preservation of
character counts. A single [uniqueness proof](../experiments/proof_patterns/PERMUTATIONS.md)
then shows both that the algorithms agree and that sorting an ordered
string leaves it unchanged. Without the calls to that lemma, both
equalities reached the step limit on every installation.

Check what equality means first. Two records with the same key and
different payloads may change places in a sorted permutation.
[Stability](../experiments/proof_patterns/PERMUTATIONS.md#what-if-different-elements-compare-equal)
requires preserving their relative order.

Try direct recursion when the loop already follows the definition.
Both [prefix scans](../experiments/proof_patterns/PREFIX.md#proof-time)
proved directly. On FSF 16.1.0 the median time was 1.47 seconds versus
1.73 with step lemmas. When the recursive definitions were hidden,
the step equations and a base case let the loops prove again.

## Which annotations can I remove?

Remove one fact at a time. Replay the same clients, check the same
guarantees and keep the failure location. With [two overlapping writes](../experiments/proof_patterns/README.md#four-pairs-in-isolation),
removing intermediate snapshots and assertions saved 9% of median
wall time on FSF 16.1.0. For first and last searches, both ways of
expressing absence proved and each finished first twice. Choose the
clearer expression in that case.

## How should I read the evidence?

The [proof studies](../experiments/proof_patterns/README.md#results) used
five GNATprove installations. A step limit shows what happened at that
budget. It cannot establish that an annotation is necessary. For example,
raising the budget let all five installations prove a
[bit extraction](../experiments/proof_patterns/README.md#split-shifts-and-masks-selectively)
directly.

For a larger example, open the [interactive Fast_Strings plot](../experiments/proof_frontiers/guidance.html).
Choose Count and switch between 16 bytes and 1 MiB. Compare the program's
running time with the time GNATprove spent verifying it.

The [replay instructions](../experiments/proof_patterns/README.md#replay)
give the commands and budgets. The [investigation tracker](../experiments/proof_patterns/PLAN.md#investigation-tracker)
lists the counterexamples and experiments that could change this advice.

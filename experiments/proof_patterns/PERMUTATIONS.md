# When do two sorted results have to agree?

**Prove uniqueness once and call it at the point of comparison.**
[Selection sort and bubble sort](src/permutations.adb) each proved
that their output was ordered and preserved the count of every character.
On five installations, neither client could derive equality directly
at the study budget. One call to `Unique` closed each proof.

## What the clients know

The [contracts](src/permutations.ads) use one-based strings. Both sorts
accept lengths zero through 100. `Ordered` says each character is at
least as large as every preceding character. `Same_Values` says that
the lengths match and each of the 256 characters occurs equally often.
The uniqueness lemma itself has no capacity restriction.

- `Agree` copies the input from `B` to `A`, applies selection sort to
  `A` and bubble sort to `B`, and promises `A = B`. The two results have
  the same counts because both preserve those of the common input.
- `Idempotent` applies selection sort to an already ordered string
  and promises that its value is unchanged. The old value is itself
  a sorted permutation, so the same lemma applies. The native test
  exercises this client on the result of the first sort.

Both clients call the independently proved, ghost procedure `Unique`.
The [alternative](alternatives.py) deletes only the two calls and
the ghost snapshot in `Idempotent`. It still proves the lemma and
the two sorting algorithms. The public contracts do not change.

## What if different elements compare equal?

For `Character`, if neither `X < Y` nor `Y < X` holds, then `X = Y`.
That is the step from excluding the two strict inequalities to asserting
`A (I) = B (I)` in [Unique](src/permutations.adb). The proof uses it to
remove the same character from both prefixes.

Suppose we sort records by key alone. Let `A = (2, 'a')` and
`B = (2, 'b')`. On input `[A, B]`, consider applying the same algorithms
with comparisons on the key.

| Algorithm | What happens on the tie | Result |
| --- | --- | --- |
| Selection | Maximum keeps the first maximum, then Selection swaps it with the last record | `[B, A]` |
| Bubble | The adjacent pair is already in order, so Bubble skips the swap | `[A, B]` |

Both results are sorted permutations, even counting **whole records**.
Only the second is stable. This is a worked example for a proposed
record version. The current programs sort characters.

For an ordinary sort, prove order by key and preservation of all records.
The two results must agree on the sequence of keys. Counting keys alone
would let `[A, A]` pass even though it loses `B`.

For a stable sort, also preserve the input subsequence of records for
each key, in order. Given the same input, the next output key determines
which subsequence to read and the number of earlier occurrences determines
which record to take. This suggests a [second uniqueness proof](PLAN.md#stable-sorting)
that would recover exact agreement and idempotence for stable algorithms.

## Strip matching maxima from the right

At index `I`, the prefixes through `I` have equal counts and the
suffixes strictly after `I` already match. Suppose `A (I) < B (I)`.
Every character in the left prefix is then smaller than `B (I)`.
The lemma `Absent` proves that its count there is zero. The right
prefix contains at least the occurrence at `I`, contradicting equal
counts. The opposite inequality fails by symmetry.

For example, consider two candidate results ending in `b` and `c`.
A sorted prefix ending in `b` has no `c`. If both end in `c`, removing
the last occurrence from each side preserves the counts of all other
characters and reduces the count of `c` by one on both sides.

The proof spells out this recurrence for both prefixes before the
next iteration.

```ada
Count (A, I, X) = Count (A, I - 1, X) + Boolean'Pos (A (I) = X)
```

This single quantified assertion made a difference even though `Count`
is a visible recursive expression function. Compare the simpler
[prefix scans](PREFIX.md), which use a single count at a time.

## What each sort proves

Selection sort finds a maximum of the remaining prefix and exchanges
it with the last element of that prefix. Bubble sort moves a maximum
there by adjacent comparisons. Both maintain a sorted final region in
which each element dominates every element to its left.

The shared `Swap` proof tracks counts across all prefixes. Swapping
positions `L < R` changes only prefixes ending from `L` through
`R - 1`. Those prefixes lose the old left character and gain the old
right character. The loop adds the lost occurrence to the new count
and the gained occurrence to the old count. This avoids subtraction
on natural numbers and covers duplicate values. The whole string
contains both positions, so its counts are unchanged.

## Results on 2026-12-17

Both cold repetitions agreed for each release. Z3 used 5,000 steps
and a ten-second timeout. The figures below count checks proved
inside `Permutations`, including termination and run-time checks.

| GNATprove | With Unique calls | Direct equality | Open in direct proof |
| --- | ---: | ---: | --- |
| FSF 15.0, 16.1.0 and 16.2.0 | 140/140 | 136/138 | Both client postconditions |
| Pro 27.1rc (20261210) and 28.0w (20261215) | 145/145 | 141/143 | Both client postconditions |

Dropping the calls removes two precondition checks. Both equalities
then reach the step limit. These are true claims within the contracts.
The following separate controls distinguish a missing hypothesis from
a missing proof step. We tried each once per installation in scratch.

| Edit to Unique | Only open check on all five installations | Why |
| --- | --- | --- |
| Drop `Ordered (B)` | Precondition of `Absent` on the right prefix | `"ab"` and `"ba"` have equal counts but differ |
| Replace `Same_Values` with equal lengths | Initialization of the prefix counts | `"aab"` and `"abb"` are sorted and even contain the same distinct characters |
| Drop the quantified recurrence assertion | Preservation of the prefix counts | The theorem still holds, but the induction step needs guidance at this budget |

## Replay

Run `make replay-guidance` with the [common setup](README.md#replay).
The [native test](tests/check_patterns.adb) compares each result to
an independent alphabet-order reconstruction. It enumerates all 364
strings of lengths zero through five over three characters, then checks
a descending string, a duplicate-heavy string and both extremes of the
character range. The two counterexamples above execute as assertions.

For the three controls, change just the indicated premise or assertion
in a scratch copy of the guided project and run
`gnatprove -P patterns.gpr -u permutations.adb -j4 --timeout=10 --counterexamples=off --checks-as-errors=on`.

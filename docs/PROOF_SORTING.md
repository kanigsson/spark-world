# Why two sorts agree

Suppose we replace a sorting routine. How can we show that the new
routine returns exactly the same string for every input, including
strings with repeated characters?

Consider `"baca"`. Selection sort moves a maximum to the end of the
unsorted prefix. Bubble sort moves it there through adjacent swaps.
Trying to relate their intermediate arrays would make our proof depend
on the details of both loops. Instead, ask how many possible final
answers satisfy their contracts.

## Specify each sort independently

For a one-based string of at most 100 characters, the
[selection sort specification](../experiments/proof_patterns/src/permutations.ads)
is short.

```ada
procedure Selection (S : in out String)
with
  Pre  => S'First = 1 and S'Length <= Capacity,
  Post => Ordered (S) and then Same_Values (S'Old, S);
```

Bubble sort has the same contract. `Ordered` requires every character
to be at least as large as every earlier character. `Same_Values`
requires equal lengths and equal counts of every character. Try
weakening either part on our example.

| Candidate | Ordered? | Same characters with the same counts? |
| --- | --- | --- |
| `"baca"` | No | Yes |
| `"abbc"` | Yes | No, one `a` has become a `b` |
| `"aabc"` | Yes | Yes |

The middle row is why checking length and membership would be too weak.
Each sort proves preservation of counts using the same
[swap contract](../experiments/proof_patterns/src/permutations.adb#L46).
Its own loops take care of ordering.

## Show that the contract determines one result

Imagine two candidates that both satisfy the contract. Their final
characters must agree. If the first ends in `b` and the second in `c`,
the first contains no `c` because it is ordered. The second contains at
least one. Equal counts rule that out. The symmetric argument rules
out the opposite inequality.

Remove the matching final characters. The two shorter prefixes are
still ordered, and the count of the removed character falls by one in
both. We can repeat the reasoning down to the empty string.

| Prefix still to compare | Suffix already known to agree | Remaining counts |
| --- | --- | --- |
| 4 positions | empty | two `a`, one `b`, one `c` |
| 3 positions | `c` | two `a`, one `b` |
| 2 positions | `bc` | two `a` |
| 1 position | `abc` | one `a` |
| empty | `aabc` | none |

The [ghost procedure Unique](../experiments/proof_patterns/src/permutations.adb#L20)
implements this induction. Its two loop invariants correspond to the
last two columns. The step that needed help was preserving the counts
after dropping a matching pair. An assertion expands the recursive
definition of Count once for both prefixes under the same quantifier.

## Use the result in two clients

Now we can compare the sorts directly. The caller supplies equal-length,
one-based strings within capacity. Copying B gives both sorts the same
starting contents.

```ada
procedure Agree (A : out String; B : in out String) is
begin
   A := B;
   Selection (A);
   Bubble (B);
   Unique (A, B);
end Agree;
```

The same argument proves **idempotence**. If the input is already
ordered, the input itself is a valid sorted permutation. Save a ghost
copy, call Selection and apply Unique to the old and new strings.

> **Experimental evidence**
> In the [controlled comparison](../experiments/proof_patterns/PERMUTATIONS.md#results-on-2026-12-17)
> both sorts and the lemma still proved after we removed the calls to
> Unique and the ghost copy. Both clients then reached the Z3 step limit
> on all five installations. Calling the lemma closed both equalities.

## Check what a tie means

For characters, two values that compare equal are the same character.
For records, `(2, 'a')` and `(2, 'b')` can have the same key but
different payloads. Either order satisfies a key sort that preserves
whole records. The argument above establishes agreement on the keys.

To require **stability**, preserve each key's subsequence of records
in input order. The [two-record counterexample](../experiments/proof_patterns/PERMUTATIONS.md#what-if-different-elements-compare-equal)
shows why this is a separate guarantee. The current SPARK proof covers
characters. The [record refinement](../experiments/proof_patterns/PLAN.md#stable-sorting)
is an open experiment.

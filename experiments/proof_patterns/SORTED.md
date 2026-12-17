# Where should sortedness live?

**Use a type invariant when every vector must stay sorted.** In this
example an external caller could then prove that two neighbors are in
order after an update without requiring a sorted input in its own
contract. With independent operation contracts, both calls needed that
premise. If the private part is hidden from proof, publish the fact
`Sorted (Contents'Result)` on the observer too.

## Two ways to state the guarantee

[Sorted_Vectors](api/sorted_vectors.ads) stores up to 100 characters.
`Contents` returns the active one-based string. `Sorted` orders adjacent
characters and permits duplicates. A default vector is empty.

Insertion takes a position. [Fits](api/sorted_vectors.ads) checks space,
the position and both neighbors when present. Deletion takes any valid
index. For example, inserting `b` at position 2 in `"abbc"` gives
`"abbbc"`. Deleting position 4 then gives `"abbc"`.

The [implementation](api/sorted_vectors.adb) shifts a suffix by slice
assignment. Both variants use the same predicates `Inserted` and
`Deleted` to specify the length and every output position. Neither
predicate mentions sortedness.

| Variant | Input order | Where the provider proves output order |
| --- | --- | --- |
| `sorted-invariant` (checked in) | Invariant of the private type | Default initialization and return from each update |
| `sorted-operations` | `Sorted (Contents (V))` in each update's precondition | The same expression in each update's postcondition |

The [edit](alternatives.py) changes only the specification of
`Sorted_Vectors`. The initial condition, position checks, exact edits,
bodies, clients and proof guidance remain fixed.

### Why the edits have the same meaning on sorted inputs

[Insert_Order and Delete_Order](api/sorted_clients.ads) quantify over
arbitrary candidate strings. Given sorted input and a legal position,
each exact edit implies sorted output. Insertion needs only the two
neighbor comparisons in `Fits`. Deleting an interior character makes
its old neighbors adjacent, and transitivity preserves their order.

Thus adding sorted output to the exact edit excludes no result on this
domain. The converse follows by dropping the extra conjunct. These
lemmas prove independently with null bodies. Neither caller invokes them.
An arbitrary formal parameter of the operation-only type still needs
evidence that its contents are sorted.

## What the caller can prove

[After_Insert and After_Delete](api/sorted_clients.adb) each call one
operation. Given an arbitrary position `K` that will have a successor,
they both promise

```ada
K < Contents (V)'Length
and then Contents (V) (K) <= Contents (V) (K + 1)
```

First both callers require sorted input. Then `--omit-order` removes
only that premise from each caller's precondition in scratch. It keeps
the position and capacity requirements and the independent lemmas.

### Results on 2026-12-17

Each cell counts full passes across two cold runs on each of FSF 15.0,
FSF 16.1.0, FSF 16.2.0, Pro 27.1rc (20261210) and Pro 28.0w (20261215).

| Client precondition | Provers | Type invariant | Operation contracts |
| --- | --- | ---: | ---: |
| With input order | Z3 and cvc5 | 10/10 | 10/10 |
| With input order | Z3 alone | 10/10 | 10/10 |
| Without input order | Z3 and cvc5 | 10/10 | 0/10 |

In the last cell only the **two call preconditions** remained open.
For example, knowing that a character fits at the front gives no
information about a later pair. A caller can supply sortedness through
its own precondition, through initialization or through an earlier
operation's postcondition.

The client package had 26 checks in both variants. The provider had
60 with the invariant and 49 with operation contracts. The additional
11 were a check on the default value, two at update exits, seven before
calls to `Contents` in contracts and one range check in the invariant.
The operation version proves sortedness as part of each existing
postcondition. A check count alone does not measure proof difficulty.

### How much does the private part matter?

An Ada private type still allowed the prover to use private information
here. In three separate scratch runs per installation we put this pragma
immediately after `private` in the type-invariant version.

```ada
pragma Annotate (GNATprove, Hide_Info, "Private_Part");
```

| Client input order | Public postcondition of Contents | Full passes |
| --- | --- | ---: |
| Required | Bounds only | 5/5 |
| Omitted | Bounds only | 0/5 |
| Omitted | Bounds and `Sorted (Contents'Result)` | 5/5 |

Here the two open checks were the **client postconditions**. The calls
were legal, but the callers could no longer establish the order of the
returned characters. In the third run we appended
`and Sorted (Contents'Result)` to the original observer postcondition.
The provider proved it from the invariant and the clients could use
it directly. This is the combination to try when the representation
must stay hidden from proof.

## Proof time

Four fresh FSF 16.1.0 rounds ran serially on an AMD Ryzen 9 3950X with
32 logical CPUs. The order reversed each round. Each of five one-second
samples before the session showed less than one logical CPU busy. During
proofs we sampled Linux CPU counters about every 100 ms and subtracted
the CPU time charged to the invocation. Estimated other activity averaged
1.38 to 1.54 logical CPUs per invocation.

| With input order | Wall seconds, median (range) | CPU seconds, median (range) |
| --- | ---: | ---: |
| Type invariant | 4.425 (4.399–4.502) | 7.880 (7.862–7.950) |
| Operation contracts | 4.223 (4.155–4.268) | 7.377 (7.368–7.388) |

Operation contracts saved about 0.20 seconds of median wall time for
this complete two-package proof. The timing covers one installation
and includes the clients and independent lemmas.

## Replay

Use the [common setup](README.md#replay). Run from this directory.

```sh
make replay-sorted
make replay-sorted OPTIONS=--api-z3
make replay-sorted OPTIONS=--omit-order
```

The budget is 5,000 steps, four jobs and a ten-second timeout. The last
command deliberately exits nonzero and preserves the failed preconditions
in the reports. To reproduce the visibility test, use the invariant
source tree from each replay, make the indicated specification edits and
rerun the corresponding proof command from `results.json` in a fresh
directory. For timings select one installation and run
`make replay-sorted WORKERS=1 REPS=4` on an idle host.

The [native test](tests/check_sorted.adb) performs 1,129,498 checks per
variant with assertions enabled. It covers lengths zero through 100,
every legal insertion and deletion position and every adjacent pair in
each result. It uses repeated characters, both allowable insertion
bounds and values strictly between distinct neighbors. It compares
against independently concatenated strings and checks that deleting
the new character restores the original.

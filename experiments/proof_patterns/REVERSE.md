# Do two reversals need an extensionality lemma?

**State the result as `Model (A) = Model (B)`.** Both this goal and
pointwise equality proved directly on five GNATprove installations.
The shorter goal avoids two index checks. Neither version needed a
lemma call or an intermediate assertion.

## Two implementations, one client

[In_Place](api/reversals.adb) calls [Swap](api/update_clients.ads) on
positions `I` and `N + 1 - I` for the first half of the vector.
After each swap, the middle still has its original values and the two
ends are in their final positions. For an odd length the remaining
middle character maps to itself. Lengths zero and one require no swaps.

[Rebuilt](api/reversals.adb) starts from `Empty` and calls
[Push](api/vectors.ads) in reverse input order. Its invariant describes
the length and contents of the prefix already built. Both
[contracts](api/reversals.ads) specify the length and the source
position of every output character.

[Compare](api/reverse_clients.adb) copies its input into `A`, reverses
that copy in place and assigns the rebuilt vector to `B`. The
[alternative](alternatives.py) changes just its postcondition.

| Variant | Client goal |
| --- | --- |
| `reverse-model` | `Model (A) = Model (B)` |
| `reverse-pointwise` | Same length and matching characters at every index of `Model (A)` |

[Equivalent](api/reverse_clients.ads) proves both directions for arbitrary
one-based strings up to capacity, including unequal lengths. Equal length
ensures that each index on the left is valid on the right. Ada string
equality also allows shifted bounds, so using the *same* index on each
side relies on the one-based model. The client never calls this lemma.

As a control, we shortened each reversal contract in turn to guarantee
only the length and proved just the client on FSF 16.1.0. In all four
cases the only open check was the postcondition of `Compare`. Each goal
uses the content guarantee from both providers.

## What mattered inside the swap loop

The successful invariant uses the same observer as `Swap` and chooses
between two values.

```ada
(for all K in 1 .. N =>
   Element (V, K)
   = (if K in I + 1 .. N - I
      then Element (V'Loop_Entry, K)
      else Element (V'Loop_Entry, N + 1 - K)))
```

In a separate exploratory run we changed only this invariant. One edit
replaced every `Element (X, J)` with `Model (X) (J)`. The other moved
the conditional into the index, reading the old vector once at
`(if K in I + 1 .. N - I then K else N + 1 - K)`. We tested all four
combinations with `-u reversals.adb` once per installation at the
default budget.

| Read | Conditional selects | Installations proving both reversals | Open checks in In_Place |
| --- | --- | ---: | --- |
| Model | Index | 0/5 | Preservation on all five, also initialization on FSF 16.2.0 |
| Model | Value | 4/5 | Initialization and preservation on FSF 16.2.0 |
| Element | Index | 4/5 | Postcondition on FSF 16.2.0 |
| Element | Value | 5/5 | None |

This qualifies the advice from [Copy](COPY.md). There the loop calls
`Replace`, which specifies an update to the model. Here `Swap` describes
the effect in terms of `Element`. Matching the observer in the callee's
contract is a useful first try. The two middle rows show why the choice
of observer alone does not explain the outcome.

## Results on 2026-12-17

Each row covers two fresh runs per goal on each of FSF 15.0, FSF 16.1.0,
FSF 16.2.0, Pro 27.1rc (20261210) and Pro 28.0w (20261215).

| Goal | Shared checks | Reversals | Client and equivalence | Z3 and cvc5, full passes | Z3 only, full passes |
| --- | ---: | ---: | ---: | ---: | ---: |
| Model | 71 | 35 | 8 | 10/10 | 4/10 |
| Pointwise | 71 | 35 | 10 | 10/10 | 4/10 |

**All reversal and client checks proved with Z3 alone too.** The replay
includes the whole of `Update_Clients` because it provides `Swap`.
On FSF 16.2.0 and both Pro releases, Z3 alone reached the step limit
on preservation in [Fill](REPLACE.md), which neither algorithm calls.
The runner reports those trials as failures.

## Proof time

After the parallel jobs stopped, three fresh rounds ran with one worker
and four proof jobs on the same [host as Copy](COPY.md#timing-and-machine-load).
Each of five one-second samples before the session showed less than
one logical CPU busy. Estimated other activity during the proofs averaged
1.42 to 1.51 logical CPUs per invocation.

| FSF 16.1.0 | Wall seconds, median (range) | CPU seconds, median (range) |
| --- | ---: | ---: |
| Model | 6.072 (6.071–6.073) | 11.102 (11.049–11.102) |
| Pointwise | 6.067 (6.048–6.069) | 11.213 (11.184–11.257) |

The median wall times differed by five milliseconds for the entire
proof. These measurements give little reason to prefer either goal.

## Replay

Use the [common setup](README.md#replay) and run from this directory.

```sh
make replay-reverse
make replay-reverse OPTIONS=--api-z3
```

Both commands use four proof jobs, 5,000 steps and a ten-second timeout.
The second exits nonzero on the three installations affected by `Fill`.

The [native test](tests/check_reversals.adb) runs 20,604 checks per goal
with assertions enabled. It tests every length from zero through 100
with distinct characters and with a repeating three-character pattern.
It checks both results against the original text. Starting full and
popping down to empty leaves unused storage in the in-place copy that
may differ from the fresh vector. Only the active contents should agree.

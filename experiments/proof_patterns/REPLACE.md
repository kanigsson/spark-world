# Delta aggregate or pointwise update?

For this vector, keep the short delta contract. If a loop has trouble
proving what survives the write, try indexing the model directly in its
invariant. That change closed all six open proofs with Z3 alone. When
clients need to stay with `Element`, the pointwise contract also worked
on all five installations.

## What changed

[Replace](api/vectors-updates.adb) writes one character to an existing
position. The [specification](api/vectors-updates.ads) requires a positive
index no greater than the current length. The replay [changes only the
postcondition](alternatives.py) between these two forms.

```ada
-- Delta
Post => Model (V) = (Model (V'Old) with delta I => X)

-- Pointwise
Post => Model (V)'Length = Model (V'Old)'Length
  and then (for all K in Model (V'Old)'Range =>
              Model (V) (K) = (if K = I then X else Model (V'Old) (K)))
```

The length equality matters. Without it, a result with extra characters
could satisfy the quantified clause. [Equivalent](api/update_clients.ads)
proves both directions for arbitrary one-based models up to capacity,
including candidate results with the wrong length. The old model must
contain the position being written. The one-based domain lets us use
the same index on both sides of Ada array equality.

The implementation lives in a child of [Vectors](api/vectors.ads) so it can
write the private array. The [clients](api/update_clients.adb) use the public
API and never call the equivalence lemma. Both variants use functional
`Push`. The [Push study](API.md) still proves just `Vectors` and `Clients`.

## Where the difference appeared

Four straight-line clients proved with either contract, even with Z3
alone. They needed no assertions or lemmas.

| Client | What the caller establishes |
| --- | --- |
| `Read_Back` | The index remains valid and the new value can be read back |
| `Preserve` | A different valid index keeps its value |
| `Overwrite` | Two writes to the same index have the effect of the second write alone |
| `Swap` | Two writes exchange the selected values and preserve every other position, including when the indices coincide |

The fifth client, `Fill`, calls `Replace` on each position of a nonempty
range. It maintains the length and a second invariant covering both
the filled portion and the untouched positions.

```ada
(for all K in 1 .. Length (V'Loop_Entry) =>
   Element (V, K) =
     (if K in First .. I then X else Element (V'Loop_Entry, K)))
```

With just Z3, three installations reached the 5,000-step limit on
**preservation of this invariant** with the delta contract. Initialization,
the length invariant and the provider all proved. An exploratory assertion
`pragma Assert (Element (V, I) = X);` after the write proved on all three
but left preservation open.

In a second comparison we changed exactly two reads in the invariant.
The postcondition of `Fill` still uses `Element`.

```ada
(for all K in 1 .. Length (V'Loop_Entry) =>
   Model (V) (K) =
     (if K in First .. I then X else Model (V'Loop_Entry) (K)))
```

The contract of `Element` relates these expressions at every valid index.
The second form uses the same indexing as the update contract. It proved
without extra assertions, invariants or lemmas. This experiment does not
establish which prover transformation caused the difference.

## Results on 2026-12-17

With [Z3 and cvc5](api.gpr) and the original invariant, all 20 cold
trials proved. Each had 27 checks in the shared parent, 4 for delta or
5 for pointwise in the provider, and 40 in the client package including
the equivalence proof. The extra check is in the pointwise postcondition,
which indexes two strings.

With **Z3 alone**, the table shows checks proved per run. Both repetitions
agreed in each cell. Each pair of columns holds the invariant fixed.

| GNATprove | Element, delta | Element, pointwise | Model, delta | Model, pointwise |
| --- | ---: | ---: | ---: | ---: |
| FSF 15.0 | 71/71 | 72/72 | 71/71 | 72/72 |
| FSF 16.1.0 | 71/71 | 72/72 | 71/71 | 72/72 |
| FSF 16.2.0 | 70/71 | 72/72 | 71/71 | 72/72 |
| Pro 27.1rc (20261210) | 70/71 | 72/72 | 71/71 | 72/72 |
| Pro 28.0w (20261215) | 70/71 | 72/72 | 71/71 | 72/72 |

## Time and machine load

Six fresh FSF 16.1.0 rounds used the original invariant, Z3 and cvc5.
One GNATprove invocation ran at a time, with four jobs. The order of the
two contracts reversed each round. Each sample includes the full proof
of all three packages. The ranges overlap, so the timing gives little
reason to prefer either form.

| Contract | Wall seconds, median (range) | CPU seconds, median (range) |
| --- | ---: | ---: |
| Delta | 4.627 (4.616–4.737) | 7.925 (7.871–7.972) |
| Pointwise | 4.693 (4.680–4.731) | 8.002 (7.912–8.013) |

The AMD Ryzen 9 3950X host had 32 logical CPUs. We sampled Linux CPU
counters and CPU pressure about every 100 ms in a separate process.
Across the 12 timed proofs, average total utilization per invocation
ranged from 2.86 to 3.33 logical CPUs. Subtracting the process CPU time
reported by the runner gives an estimated 1.17 to 1.63 CPUs of other
activity. The one-minute load average stayed below 2.7 during the timing
session. Parallel release runs are excluded from this table.

## Replay

Use the [same installations and setup](README.md#replay) as the other
studies. Each run uses 5,000 steps and a ten-second timeout. From this
directory run

```sh
make replay-replace
make replay-replace OPTIONS=--api-z3
make replay-replace OPTIONS="--api-z3 --model-invariant"
```

The middle command exits nonzero on the three affected installations.
The runner requires every API check to prove and records the open
obligations in `results.md`. To repeat the timing, select FSF 16.1.0 alone
in `PROVERS` and run `make replay-replace WORKERS=1 REPS=6`. Sample host
load separately if other jobs may be active.

The [native test](tests/check_updates.adb) checks every valid pair of
indices at lengths 1 through 100, including self-swaps. It fills every
nonempty range at lengths 1 through 8 and at capacity, and centered
ranges at intermediate lengths. The 27,544,715 checks per variant include
individual element comparisons against an independently updated string.
Contracts and loop invariants execute during the tests.

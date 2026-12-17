# When does a recursive model need a step lemma?

**Use the recursive definition directly when the loop follows it.**
Both [prefix traversals](src/prefixes.adb) proved this way on five
installations. When the definition was hidden from the caller, a
proved equation for one step was enough. The maximum also needed its
value on the empty prefix.

## Keep the traversal fixed

[Resume](src/prefixes.ads) starts with the number of ones in a saved
prefix of a string. It counts the remaining ones and returns the count
for the whole string. The caller supplies `Saved = Rank (S, Done)`,
so the traversal already knows the model at its starting position.

[Maximum](src/prefixes.ads) starts at zero and scans natural numbers.
It promises `Peak (S, S'Length)`. To connect its initial accumulator
to the model it needs `Peak (S, 0) = 0`, including for empty input.

All three variants keep the public specifications, recursive models,
loop computations and two invariants in each loop. The [generator](alternatives.py)
edits only `prefixes.adb` in scratch.

| Variant | Model definition in loop proof | Extra guidance |
| --- | --- | --- |
| `prefix-direct` (checked in) | Visible | None |
| `prefix-step` | Visible | Ghost calls proving the recurrence |
| `prefix-hidden` | Hidden | Same calls as in `prefix-step` |

For example, the rank step for positive `N` gives

```ada
Rank (S, N) = Rank (S, N - 1) + Boolean'Pos (S (N) = '1')
```

The lemma has a null body. GNATprove proves its postcondition from the
recursive definition. The loop calls it at `Done + I` before updating
the accumulator. The maximum lemma covers zero as well as positive
indices. It is called at zero before the loop and at each index inside.

In the third variant a local `Hide_Info` annotation hides the relevant
expression function body in each traversal. The lemmas still have the
definitions available. This separates proving a recurrence once from
using it at a particular index.

## Results on 2026-12-17

Two fresh repetitions agreed on each installation. Every check proved
with Z3 at 5,000 steps and a ten-second timeout.

| GNATprove | Direct | Step | Hidden with step |
| --- | ---: | ---: | ---: |
| FSF 15.0, 16.1.0 and 16.2.0 | 43/43 | 62/62 | 62/62 |
| Pro 27.1rc (20261210) and 28.0w (20261215) | 44/44 | 64/64 | 64/64 |

We tried two further edits in scratch once per installation. Each
installation reached the step limit on the same checks.

- **Hide both definitions and omit both lemmas.** Initialization and
  preservation of the accumulator equality stayed open in both loops.
  The postcondition of `Maximum` also stayed open.
- **Keep the lemmas and omit only `Peak_Step (S, 0)`.** Preservation
  proved again. Initialization of the maximum equality and the maximum
  postcondition stayed open. The empty path never calls a positive step.

The saved count explains why `Resume` needs no corresponding base call.
Even when no iterations run, the precondition already supplies the
answer. See [BWT.Ranks.Walk_Step](../../libs/spark-sais/src/core/bwt-ranks.adb#L213)
for a larger example of controlling where a recursive definition unfolds.

## Proof time

A Lean job started during the first serial session, so we excluded that
session. Before repeating it, five one-second samples each showed less
than one logical CPU busy. No Lean or Lake process appeared in the new
session's one-second checks. The [CPU sampling method](COPY.md#timing-and-machine-load)
estimated 1.06 to 1.44 logical CPUs of other work per invocation.

Four fresh rounds on FSF 16.1.0 used one worker, four proof jobs and
alternating order. Only the Prefixes unit was selected for proof.

| Variant | Wall seconds, median (range) | CPU seconds, median (range) |
| --- | ---: | ---: |
| Direct | 1.467 (1.463–1.489) | 2.737 (2.725–2.772) |
| Step | 1.731 (1.727–1.755) | 3.893 (3.887–3.966) |
| Hidden with step | 1.721 (1.707–1.750) | 3.877 (3.857–3.906) |

The direct proof saved about a quarter second for these two traversals.
The two lemma variants had overlapping ranges. The measurements include
the cost of proving the lemmas.

## Replay

Run `make replay-prefix` with the [common setup](README.md#replay).
Each variant now runs all 13,230 checks in [check_patterns](tests/check_patterns.adb)
with assertions enabled. Prefix cases cover every saved position in
`"0101100"`, empty inputs and a maximum of `Natural'Last`. The proof
selects `-u prefixes.adb` and does not use the Fields budget.

For the two controls, generate the first body with
`prefix_steps(body, lemmas=False, hidden=True)`. For the second, remove
the call at zero from the generated `prefix-hidden` body. Rerun the
proof command from `results.json` in fresh copies of the project.

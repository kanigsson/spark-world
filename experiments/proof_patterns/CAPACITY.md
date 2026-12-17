# Who handles a full vector?

**Use a precondition when the caller already knows there is room.**
For a loop that runs until the first rejection, a success flag keeps the
capacity test in one place. Specify both when the flag is true and what
happens to the contents when it is false. The clients needed both facts.

## Guard or attempt

[Push](api/vectors.ads) requires `Length (V) < Capacity` and appends one
character. [Try_Push](api/attempts.adb) accepts any vector. It tests that
same condition and calls the very same `Push` on success.

[Compare](api/capacity_clients.adb) takes two copies of an arbitrary
input. It guards the first push and calls `Try_Push` unconditionally
on the second. It proves that both results have the same model, that
the flag reports available space and that the result is the requested
append or the unchanged input.

The other two clients fill a vector and retry once. With a single slot
left the first iteration fills it and the second reports failure. An
initially full vector goes straight to failure. Starting empty requires
101 attempts. The only difference inside the loops is who checks space.

```ada
-- Guarded
Accepted := Length (V) < Capacity;
if Accepted then
   Push (V, X);
end if;

-- Reported
Try_Push (V, X, Accepted);
```

Both loops record the number of free slots at entry in a ghost constant
`Free`. On attempt `I`, acceptance means `I <= Free`. The length has
grown by `Natural'Min (I, Free)`. The old prefix is intact and every
new character equals `X`. The invariants run before the exit, so they
also cover the failed retry. The [postconditions](api/capacity_clients.ads)
require rejection and the exact filled string.

The ghost function `Filled` takes the old model as an argument. Writing
the aggregate bound inline as `Capacity - Length (V'Old)` triggered a
GNATprove translation failure on FSF 16.1.0. We reproduced the same
unbound old-value symbol on all five installations with the simpler
postcondition `S = String'[1 .. S'Old'Length => X]` on a string fill.
Using the parameter length inside `Filled` keeps the intended old bound.

## What does the flag promise?

A second comparison changes only the [Try_Push contract](api/attempts.ads).
The checked-in version says

```ada
Accepted = (Length (V'Old) < Capacity)
and then (if Accepted
          then Model (V) = Append (Model (V'Old), X)
          else Model (V) = Model (V'Old))
```

The [alternative](alternatives.py) uses `Contract_Cases`, with guards
`Length (V) < Capacity` and `Length (V) = Capacity` on entry. Each case
states the flag and the resulting model together. GNATprove checks the
guards for completeness and disjointness. The independent `Equivalent`
lemma proves the same relation for arbitrary one-based input and output
strings up to capacity, including incorrect candidate outputs and flags.

## Results on 2026-12-17

Two repetitions on FSF 15.0, FSF 16.1.0, FSF 16.2.0, Pro 27.1rc
(20261210) and Pro 28.0w (20261215) agreed. Both client loops and the
single-attempt comparison are present in every trial.

| Try_Push contract | Vectors | Attempts | Capacity_Clients | Z3 and cvc5 | Z3 alone |
| --- | ---: | ---: | ---: | ---: | ---: |
| Post | 27 | 5 | 47 | 10/10 | 10/10 |
| Contract_Cases | 27 | 8 | 47 | 10/10 | 10/10 |

On FSF 16.1.0, `Guarded` had 15 checks and `Reported` had 14.
The extra check establishes the precondition of `Push`. The wrapper
itself has to establish that precondition in both trials.

In separate FSF 16.1.0 scratch proofs of the clients we removed one
fact at a time. The following checks stayed open.

| Change | Single attempt | Loop |
| --- | --- | --- |
| Call Push unconditionally in Guarded | Unaffected | Push precondition on the full vector |
| Keep the flag but drop the guarantee on failure | Equality of the two results | Initialization and preservation of length and contents in Reported |
| Keep the content guarantee conditional on entry length but omit the flag guarantee | Correctness of the flag | Initialization and preservation of the acceptance invariant in Reported |

## Proof time

Four fresh FSF 16.1.0 rounds used one worker and four proof jobs.
We reversed the order each round. The five one-second samples before
the session all showed less than one logical CPU busy. Using the
[same monitoring as Copy](COPY.md#timing-and-machine-load), estimated
other activity averaged 1.34 to 1.87 logical CPUs per invocation.

| Try_Push contract | Wall seconds, median (range) | CPU seconds, median (range) |
| --- | ---: | ---: |
| Post | 5.126 (4.884–5.131) | 8.482 (8.473–8.518) |
| Contract_Cases | 5.090 (5.071–5.155) | 8.511 (8.495–8.559) |

The ranges overlap. These timings compare two specifications of the
wrapper. Both invocations include both clients.

## Replay

Use the [common setup](README.md#replay) and run from this directory.

```sh
make replay-capacity
make replay-capacity OPTIONS=--api-z3
```

Each uses 5,000 steps and a ten-second timeout. For serial timings
select one installation and set `WORKERS=1 REPS=4`.

The [native test](tests/check_capacity.adb) runs 51,811 checks per
variant with assertions enabled. It starts at every length from zero
through 100, compares both results with an independent string, retries
with a different character, pops one character and checks that another
attempt succeeds in the freed slot.

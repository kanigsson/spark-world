# Which contract should a vector expose?

Start with the functional form for this vector. It expresses composition
directly, and the clients that read just one element needed no extra help.
All three forms proved with Z3 and cvc5. With Z3 alone, one client proved
more often with the functional form. Adding the predicate to the equality
gave no additional full proofs.

## One implementation, three contracts

[Vectors](api/vectors.ads) stores up to 100 characters. Its ghost model
returns a one-based string containing just the occupied prefix. Each
[generated variant](alternatives.py) changes the postcondition of `Push`.
The [implementation](api/vectors.adb) always increments the length and
writes one character.

```ada
-- Functional
Post => Model (V) = Append (Model (V)'Old, X)

-- Predicate
Post => Is_Append (Model (V)'Old, X, Model (V))

-- Enriched
Post => Model (V) = Append (Model (V)'Old, X)
        and Is_Append (Model (V)'Old, X, Model (V))
```

`Append` is string concatenation. `Is_Append` specifies length, preservation
of every previous position and the last character. The ghost procedure
[Equivalent](api/clients.ads) proves both implications for **every** candidate
result in the model domain, including a result of the wrong length. The
one-based restriction matters because Ada string equality compares by
position while the predicate reuses the old indices. No client calls
the lemma.

A similar predicate appears in
[Unicode_Text.Models](../../libs/unicode_text/src/unicode_text-models.ads).
That library models Unicode scalars with SPARKlib sequences. Results for
Ada strings need a separate check before applying them there.

## What callers have to prove

All [client bodies](api/clients.adb) are identical across variants.
The five straight-line clients need no assertions or lemma calls.
Each loop has one invariant.

| Client | Obligation |
| --- | --- |
| `Push_Two` | Establish room for the second call and compose two model appends |
| `Read_Last` | Read back the character at the new length |
| `Preserve` | Show an arbitrary old index stays valid and keeps its value |
| `Extend` | Concatenate a string by pushing its characters in a loop |
| `Cancel` | Restore the original contents with a push followed by a pop |
| `Build_Both` | Compare extending then pushing with extending by the combined string |
| `Filter` | Preserve order while dropping every occurrence of a given character |

For example, `Cancel` promises equality of models. A pop can leave data
in an unused slot. Comparing the entire private records would ask for a
stronger property than restoration of the contents.

`Filter` gives the most interesting result. Its recursive model `Without`
either keeps the previous prefix or appends the current character.
The loop states the corresponding equality after each iteration.

```ada
pragma Loop_Invariant (Model (V) = Without (S, I, X));
```

## Results on 2026-12-17

With [Z3 and cvc5 at 5,000 steps](api.gpr), all five GNATprove
installations proved all three variants in both cold repetitions. The
functional and predicate variants each had 92 checks. The conjunction
had 93. All seven clients used the same proof guidance.

With **Z3 alone** at the same budget, only `Filter` had open checks.
The table counts checks proved in each repetition. Both runs agreed.

| GNATprove | Functional | Predicate | Enriched |
| --- | ---: | ---: | ---: |
| FSF 15.0 | 90/92 | 90/92 | 91/93 |
| FSF 16.1.0 | 92/92 | 92/92 | 93/93 |
| FSF 16.2.0 | 92/92 | 92/92 | 93/93 |
| Pro 27.1rc (20261210) | 92/92 | 91/92 | 93/93 |
| Pro 28.0w (20261215) | 92/92 | 91/92 | 93/93 |

FSF 15 reached the step limit on invariant preservation and the final
postcondition with every contract. On both Pro builds the predicate
variant proved preservation and reached the limit on the **postcondition**
alone. The results show sensitivity to how a fact is presented, even
after the loop invariant proves. They do not identify the cause within
GNATprove or Z3.

## Time on FSF 16.1.0

The functional and predicate timings overlap. The enriched contract
took slightly longer in this sample. Each measurement covers the entire
API proof, including the provider, clients and equivalence lemma.

| Contract | Wall seconds, median (range) | CPU seconds, median (range) |
| --- | ---: | ---: |
| Functional | 5.759 (5.738–5.771) | 9.898 (9.890–9.918) |
| Predicate | 5.733 (5.676–5.770) | 9.903 (9.843–9.908) |
| Enriched | 5.998 (5.833–6.004) | 10.142 (10.133–10.159) |

We ran three fresh rounds on an AMD Ryzen 9 3950X with Z3 and cvc5,
one GNATprove invocation at a time, reversing variant order in the
second round. To repeat, select FSF 16.1.0 alone in `PROVERS` and run
`make replay-api WORKERS=1 REPS=3`. The sample is too small to rank
these contracts by speed in other projects.

## Reproduce

Configure the installations in [local.mk](README.md#replay) and run from
this directory on Linux. Each proof runs with four jobs and a ten-second
timeout. [Native tests](tests/check_vectors.adb) exercise every length from
zero to capacity, including repeated values, removal of all values and
removal of none. They compare public observations with expected strings
and run the ghost contracts with assertions enabled.

```sh
make replay-api
make replay-api OPTIONS=--api-z3
```

Both commands require complete proof. The second exits nonzero on the
three affected installations and records the open obligations in
`results.md`. Each run retains its generated sources, logs, proof reports,
tool identities and timings outside Git.

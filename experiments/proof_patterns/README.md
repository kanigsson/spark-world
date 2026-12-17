# Proof patterns

Six studies compare contracts across vector package boundaries.

- [Push](API.md) compares `Append`, `Is_Append` and their conjunction
  across seven clients.
- [Replace](REPLACE.md) compares a delta aggregate with a pointwise update
  across five clients. A second experiment changes how a loop observes
  the vector.
- [Copy](COPY.md) compares the same two invariant forms on a shifted
  source slice, then tests what callers can prove with just length
  and element observations.
- [Reverse](REVERSE.md) compares whole-model and pointwise equality
  for the results of two reversal algorithms.
- [Sorted vectors](SORTED.md) compares a private type invariant with
  sortedness in the contracts of insertion and deletion. The clients
  check arbitrary neighbors after an update.
- [Bounded append](CAPACITY.md) compares guarding a push with checking
  its success flag, then compares a postcondition with `Contract_Cases`.

A [separate comparison](PREFIX.md) tests when a recursive model needs
a step lemma. The [plan](PLAN.md) tracks further examples.

## Which proof annotations help?

Each example has a [proved implementation](src/), a second use of the
technique and a [controlled edit](alternatives.py) to its proof guidance.
The two versions share the same public contracts, ghost models and algorithm.

| Question | First example | Second example |
| --- | --- | --- |
| [Can an 8-bit subtotal wrap?](#bound-the-subtotal) | Count matches | Sum record sizes |
| [Which indices should a helper use?](#describe-slid-slices-in-the-callers-indices) | Find a pair | Validate digits |
| [What survives a write?](#describe-what-the-loop-has-left-untouched) | Fill a range | Redact digits |
| [When should I split a bit operation?](#split-shifts-and-masks-selectively) | Extract a field | Round down |
| [How do I connect a loop to recursion?](#track-the-model-of-the-processed-prefix) | Resume a count | Find a maximum |
| [How do I prove existence?](#keep-a-witness) | Find a maximum | Detect a drop |
| [How does one bit affect the total?](#account-for-a-single-bit) | Reserve a slot | Move a reservation |

Run `make replay` for a cold comparison. To reuse earlier proofs when
adding a release, run `make -C tools/research OPTIONS="--only patterns"`
from the repository root with the [shared runner](../../tools/research/README.md).

## Results

All fourteen guided examples proved on each installation. The table
counts **alternatives** that proved after the edit, out of two per column.
Both cold runs agreed in every cell on x86-64 Linux on 2026-12-17.

| GNATprove | Subtotals | Sliding | Frames | Fields | Prefixes | Witnesses | Accounting | Guided checks proved |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| FSF 15.0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 259/259 |
| FSF 16.1.0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 259/259 |
| FSF 16.2.0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 259/259 |
| Pro 27.1rc (20261210) | 0 | 0 | 0 | 2 | 0 | 0 | 0 | 264/264 |
| Pro 28.0w (20261215) | 0 | 0 | 0 | 2 | 0 | 0 | 0 | 264/264 |

We chose the [budgets](patterns.gpr) after exploratory runs to expose
differences. Fields uses cvc5 at 2,500 steps. The other six packages use
Z3 at 5,000 steps. Each open example reached the step limit on **one**
obligation, identified below. These are observations about whole
distributions. Step accounting and the generated obligations can vary
across releases, and a step limit says nothing about whether a claim is true.

### Bound the subtotal

[Window and Batch](src/subtotals.adb) use a byte as a local accumulator.
Keep a bound alongside the equation relating the subtotal to the two
prefixes. After `I` comparisons there are at most `I` hits. Before the
last addition in a 255-element window that gives room for one more.
For records of up to three bytes, use `3 * I` and cap the batch at 85.

Removing just the bound leaves **preservation of the prefix equation** open
in both loops. Modular addition permits wraparound, so the issue shows up in
the functional proof. See [Fast_Strings.Count.Tally](../../libs/fast_strings/src/fast_strings.adb#L277).

### Describe slid slices in the caller's indices

[Has_Pair](src/sliding.adb) passes two slices to a helper whose parameters
are indexed from 1 to 32. If the first slice starts at 41 and the gap is 5,
`Left (1)` denotes `S (41)` and `Right (1)` denotes `S (46)`. Equal-length
arrays compare by position. The helper's precondition records the slice
equalities. Its invariant and postcondition quantify over the original
positions, so the caller can use the result directly.

The alternative quantifies over the helper's one-based parameters. Each
helper still proves, but the **caller's postcondition** stays open. Moving
an existential witness between ranges is one instance. The same issue
arises for the universal property in `All_Digits`. See
[Fast_Strings.May_Match.Possible](../../libs/fast_strings/src/fast_strings.adb#L114).

### Describe what the loop has left untouched

[Fill and Redact](src/frames.adb) call a procedure whose contract says
exactly which character changes. A frame invariant compares the remaining
characters with `S'Loop_Entry`. Keep it alongside the property of the
completed prefix.

Remove the frame and `Fill` cannot establish its **postcondition** outside
the target range. In `Redact` the missing fact is needed sooner. To decide
whether the next character was originally a digit, the loop needs the
untouched suffix for **preservation of the processed-prefix invariant**.
See [Ore.Bit_Cursors.Put_Bits](../../libs/ore/src/ore-bit_cursors.adb#L390).

### Split shifts and masks selectively

[Extract](src/fields.adb) relates a right shift to division by a power of
two, then a mask to a remainder. The arithmetic [contract](src/fields.ads)
limits both distances to 0 through 15 because `2**16` would be zero in
`Unsigned_16`. Omitting both assertions leaves the **postcondition** open
on the three FSF installations at 2,500 steps.

Try the direct proof first. Both Pro builds proved `Extract` directly at
that budget. At 10,000 steps all five proved it directly. The figures
below are the step counts reported for individual `Extract` obligations
in that second experiment. The split reduces the largest step count.
It also adds two obligations, so this alone cannot establish a time saving.

| GNATprove | Direct postcondition | Shift assertion | Mask assertion | Remaining postcondition |
| --- | ---: | ---: | ---: | ---: |
| FSF 15.0 | 2,699 | 1,127 | 792 | 1 |
| FSF 16.1.0 | 2,639 | 1,174 | 804 | 1 |
| FSF 16.2.0 | 3,893 | 1,758 | 1,736 | 1 |
| Pro 27.1rc and 28.0w | 2,313 | 815 | 725 | 1 |

All five proved `Round_Down` directly at both budgets, even though it also
combines two operations. The [Ore.Bits lemmas](../../libs/ore/src/ore-bits.adb#L660)
include a 64-bit case beyond the scope of this experiment.

### Track the model of the processed prefix

[Resume and Maximum](src/prefixes.adb) maintain equality with a
[recursive ghost function](src/prefixes.ads) at the loop's current index.
Choose a recurrence whose last step matches one iteration. A saved count
must equal the model at the saved position, including when the loop is empty.
The [step lemma experiment](PREFIX.md) keeps both invariants and varies
which facts about the recursive definition the loop can use.

Retaining only a bound on the count or the comparison with the current
sample leaves the **postcondition** open in both cases. The equality
summarizes the entire processed prefix. See
[BWT.FM_Index.Rank](../../experiments/BWT/src/bwt-fm_index.adb#L99).

### Keep a witness

[Maximum](src/witnesses.adb) promises an upper bound that occurs in the
input. A loop that returned `Integer'Last` would meet the upper bound
alone. Keep the index of a sample equal to the running maximum in a
ghost variable. At loop exit that index witnesses the existential claim.
Compare [Prefixes.Maximum](src/prefixes.adb), whose goal instead names a
recursive model.

In `Has_Drop`, a witness is needed only after a decrease. While `Found`
is false, prove that every adjacent pair seen so far is ordered. Once
it becomes true, remember the right index of a decreasing pair. Keeping
the index bounds but removing the link to the values leaves the
**postcondition** open in each example. The same idea appears in
[BWT.Permutations.Inverse](../BWT/src/bwt-permutations.adb), which
records a preimage for each visited position.

### Account for a single bit

[Reserve](src/accounting.adb) sets a free bit. Its [contract](src/accounting.ads)
describes the exact update and says that the total rises by one. To
connect the two, `Marked` compares prefix counts before and after the
write. A prefix ending before the bit has the same count. Every longer
prefix that includes the bit gains one.

For `Move`, clear the source and apply the same lemma **backwards**.
Restoring the source would recreate the saved bitmap, so clearing it
lost exactly one. Reserving the target adds it back. The alternative
removes both calls to `Marked` and their ghost snapshots. Each operation
still proves which bits change, but the **count in its postcondition**
stays open. See [BWT.Counting](../BWT/src/bwt-counting.adb).

## Historical timing of the first ten examples

On the ten guided examples, Pro 28.0w took **25% less wall time** than
FSF 16.1 and **46% more CPU time**. The [first-match study](../proof_frontiers/FORMS.md#end-to-end-verification-time)
also found lower elapsed time with higher CPU consumption, though the
CPU difference was much smaller on that workload.

| GNATprove | Wall seconds, median (range) | CPU seconds, median (range) |
| --- | ---: | ---: |
| FSF 15.0 | 4.598 (4.588–4.627) | 11.507 (11.344–11.570) |
| FSF 16.1.0 | 4.634 (4.553–4.715) | 12.040 (11.926–12.043) |
| FSF 16.2.0 | 4.780 (4.568–4.823) | 11.931 (11.885–12.030) |
| Pro 27.1rc (20261210) | 3.325 (3.270–3.382) | 18.005 (17.857–18.058) |
| Pro 28.0w (20261215) | 3.464 (3.251–3.489) | 17.613 (17.557–17.677) |

These measurements predate Witnesses, Accounting and the API study.
For the current workload run `make -C tools/research time OPTIONS="--only patterns"`
from the repository root. The original samples each covered one fresh
GNATprove command on five packages at the default budgets, with four jobs.
We ran three rounds on an AMD Ryzen 9 3950X, reversing installation order
in the second.
The alternative proofs have open checks and their times appear separately
in `timings.md`. These results compare whole distributions. They cannot
tell us how much of the difference comes from solver scheduling or from
work before the solvers run.

## Replay

Use Linux, Python 3.11+, GNAT with Ada 2022 support, GPRbuild and complete
GNATprove distributions with their bundled runtimes and solvers. Run from
this directory.

```sh
make test flow prove
make replay
make replay FIELD_STEPS=10000
```

`make prove` checks the guided sources, functional Push, delta Replace,
observer-only Copy, whole-model equality for Reverse, the sorted vector
type invariant and the bounded append postcondition with the repository pin.
`make replay-api` runs just the Push comparison.
`make replay-replace`, `make replay-copy`, `make replay-reverse`,
`make replay-sorted` and `make replay-capacity` select the other API studies.
Use `make replay-prefix` for the recursive models and step lemmas.
`make replay` defaults to `gnatprove` on PATH. To compare installations,
set `PROVERS` in an ignored `local.mk` to a space-separated list of
absolute GNATprove executable paths. Set `REPS` for repetitions and
`WORKERS` for concurrent trials. Both default to two.

1. Freeze the current sources and generate the alternatives in a copy.
   Run [1,591 checks](tests/check_patterns.adb) on each set of small examples,
   [40,234 checks](tests/check_vectors.adb) per Push variant,
   [27,544,715 checks](tests/check_updates.adb) per Replace variant,
   [2,782 checks](tests/check_copies.adb) per Copy variant,
   [20,604 checks](tests/check_reversals.adb) per Reverse variant,
   [1,129,498 checks](tests/check_sorted.adb) per sorted vector variant
   and [51,811 checks](tests/check_capacity.adb) per bounded append
   variant, all with assertions enabled.
2. Run each proof in a fresh directory with `GNATPROVE_CACHE` unset,
   four jobs, a ten-second timeout and counterexamples disabled. The
   guided proof checks each installation end to end.
3. Inspect the GNATprove reports for coverage of all bodies including
   nested helpers, termination, public contracts and the intended guidance.
   Fail on unexpected obligations, assumptions, skipped or justified checks,
   timeouts, unsupported installations or tool errors. Only a guidance
   alternative may run out of steps, and only on its [listed obligation](replay.py).
   If it proves, the summary names it so we can revisit the advice.

The printed directory contains `results.md`, `results.json`, sources,
logs and proof reports. The JSON records the checkout revision, input and
tool hashes, commands and per-run outcomes. Use `TMPDIR` to retain the
evidence outside Git. The Python runner, runtime tests and report parsing
are outside the SPARK proof. The real projects linked above illustrate
the patterns and have their own proof targets.

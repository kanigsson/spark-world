# Proof patterns

Use the [proof guide](../../docs/PROOF_GUIDE.md) to start from a failing
check or the [investigation tracker](PLAN.md#investigation-tracker) to
pick up an open question.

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
| [When do sorted permutations agree?](PERMUTATIONS.md) | Compare two sorts | Sort an ordered string |
| [Which suffix should the invariant describe?](#move-the-start-of-the-suffix) | Count matches | Find the first match |
| [Do overlapping writes need a snapshot?](#compose-overlapping-writes) | Paint two ranges | Shift a range twice |
| [How should I express absence?](#exclude-earlier-or-later-matches) | First match | Last match |

Run `make replay` for a cold comparison. To reuse earlier proofs when
adding a release, run `make -C tools/research OPTIONS="--only patterns"`
from the repository root with the [shared runner](../../tools/research/README.md).

## Results

All 22 guided examples proved on all five installations. Each cell below
counts **alternatives** that proved after the edit, out of two per row.
Both cold repetitions agreed on x86-64 Linux on 2026-12-17. The three
FSF versions agreed with one another, as did the two Pro releases.

| Example pair | FSF 15.0, 16.1.0, 16.2.0 | Pro 27.1rc (20261210), 28.0w (20261215) |
| --- | ---: | ---: |
| Subtotals | 0 | 0 |
| Sliding | 0 | 0 |
| Frames | 0 | 0 |
| Fields | 1 | 2 |
| Prefixes | 0 | 0 |
| Witnesses | 0 | 0 |
| Accounting | 0 | 0 |
| Permutations | 0 | 0 |
| Suffixes | 0 | 0 |
| Overlaps | 2 | 2 |
| Searches | 2 | 2 |
| **Guided checks proved per installation** | **490/490** | **501/501** |

We chose the [budgets](patterns.gpr) after exploratory runs to expose
differences. Fields uses cvc5 at 2,500 steps. The other ten packages use
Z3 at 5,000 steps. Each open example reached the step limit on **one**
obligation, identified below. Step accounting and the generated obligations
can vary across releases. A step limit says nothing about whether a claim
is true. Concurrent Lean jobs were active during the five-installation
comparison. We [measured proof time separately](#proof-time-for-all-22-examples)
on FSF 16.1.0 after those jobs stopped.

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

### Prove uniqueness once

[Selection sort and bubble sort](src/permutations.adb) each produce an
ordered string with the original character counts. One ghost procedure
proves that these two properties determine the result. Calling it closes
the **postconditions** of both `Agree` and `Idempotent`. Removing the calls
leaves both equalities open. The [uniqueness proof](PERMUTATIONS.md)
shows why preserving just the length or the set of values would be too weak.

### Move the start of the suffix

[Count and Find](src/suffixes.adb) scan backwards from the end of a
string to an arbitrary starting index `From`. At the end of iteration
`I`, state the desired result for the suffix beginning at **I**.
For the count, this gives `Total = Hits (S, I, X)`. For the first
occurrence, `Is_First (S, I, X, Position)` records both the match and
the absence of an earlier one in the processed suffix.

The alternative states only what is needed at loop exit, for example
`if I = From then Total = Hits (S, From, X)`. Both initializations
prove. On a longer input the previous iteration says nothing about the
suffix beginning at `From + 1`. **Preservation** stays open in both
loops. The independent bound on the accumulator still proves.

The [contracts](src/suffixes.ads) allow shifted bounds and an empty
suffix. The recursive count uses the successor of the last index as
its base case, so its last index must be below `Positive'Last`. The
relational search can also handle a match at `Positive'Last`.

### Compose overlapping writes

[Paint](src/overlaps.adb) fills two ranges. The second value wins in
their intersection. `Shift_Twice` shifts a range one position right
twice, retaining its first character. The second shift reads the
result of the first. For example, shifting all of `"abcd"` gives
`"aabc"`, then `"aaab"`.

In each example the guided proof names the intermediate string and
asserts the second write's effect relative to that snapshot. **Both
proved directly too.** Removing the snapshot and assertion reduced
the package from 39 to 30 checks per installation. Because the combined
alternative also changes the proof of [Frames.Fill](src/frames.adb),
we separately repeated the direct proof with the original Frames
implementation. All 34 Frames and 30 Overlaps checks proved on each
installation. For these clients the two operation contracts suffice.

### Exclude earlier or later matches

[First and Last](src/searches.adb) return an index, or zero when no
match exists. Each stops on the first match in its direction of travel.
The invariant excludes matches in the part already visited.

The [alternative](alternatives.py) replaces
`for all K in S'First .. I => S (K) /= X` with
`not (for some K in S'First .. I => S (K) = X)`, and makes the
corresponding edit from `I` through `S'Last` for the reverse search.
Both formulations proved all 18 checks on each installation. Choose
the one that reads more naturally with the surrounding contract.

## Proof time for all 22 examples

In all four rounds the guided suite finished at least three seconds
sooner and proved every check. It used more recorded CPU time. The
alternative reached the step limit on the same 17 checks each time.
Its time measures the cost of that incomplete attempt.

| FSF 16.1.0 | Proved | Wall seconds, median (range) | CPU seconds, median (range) |
| --- | ---: | ---: | ---: |
| Guided | 490/490 | 9.854 (9.619–9.955) | 30.761 (30.502–31.114) |
| Alternative | 416/433 | 13.167 (12.900–13.569) | 29.027 (28.293–29.768) |

We ran `make replay-guidance WORKERS=1 REPS=4` with `PROVERS` set to
GNATprove FSF 16.1.0 on an AMD Ryzen 9 3950X. Each invocation used a
fresh directory, four proof jobs and the [same budgets](#results).
We reversed the order on even rounds. Wall time covers GNATprove
from launch to exit. CPU time records user and system time charged
to the process and its children. Neither measure includes the native tests.

### Four pairs in isolation

**Overlapping writes** were the clearest opportunity to simplify a
successful proof. Removing the snapshots and assertions saved 9% of
median wall time and 11% of recorded CPU time. Both versions proved.
For searches the ranges overlapped and each formulation finished
first twice.

| Unit and guidance | Proved | Wall seconds, median (range) | CPU seconds, median (range) |
| --- | ---: | ---: | ---: |
| Overlaps, snapshots | 39/39 | 1.696 (1.687–1.702) | 2.913 (2.887–2.922) |
| Overlaps, direct | 30/30 | 1.538 (1.515–1.542) | 2.592 (2.579–2.636) |
| Searches, universal | 18/18 | 1.248 (1.235–1.285) | 1.684 (1.674–1.723) |
| Searches, negated existential | 18/18 | 1.244 (1.233–1.255) | 1.674 (1.662–1.700) |
| Permutations, call Unique | 140/140 | 4.143 (4.121–4.190) | 10.323 (10.289–10.420) |
| Permutations, direct equality | 136/138 | 4.199 (4.164–4.295) | 10.218 (10.128–10.339) |
| Suffixes, moving start | 34/34 | 1.419 (1.413–1.439) | 2.647 (2.636–2.691) |
| Suffixes, final start only | 30/32 | 2.394 (2.349–2.406) | 2.586 (2.561–2.595) |

The moving start saved 0.93–0.98 seconds in each round and closed
both preservation checks. Calling [Unique](PERMUTATIONS.md) closed
both client equalities with little change in elapsed time. Both
permutation variants include the cost of proving the lemma.

For each pair, repeat the same four rounds with `-u` and the selected
body, for example `-u overlaps.adb`. In the alternative copy, apply
[`alternative`](alternatives.py) to that body alone. This keeps
`Frames.Fill` fixed. Each command includes startup, so adding the
individual times would count startup repeatedly.

### Machine load

Before each session, five consecutive one-second samples each showed
less than one logical CPU busy. No Lean or Lake process appeared in
the one-second checks during the runs. We [sampled CPU activity](COPY.md#timing-and-machine-load)
every 100 ms. Activity outside the CPU time charged to GNATprove
averaged 2.48–4.65 logical CPUs out of 32 per full invocation and
0.61–2.42 per focused invocation. These estimates cannot identify
which processes accounted for the remaining activity.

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
Use `make replay-prefix` for the recursive models and step lemmas,
and `make replay-guidance` for the 11 example pairs alone.
`make replay` defaults to `gnatprove` on PATH. To compare installations,
set `PROVERS` in an ignored `local.mk` to a space-separated list of
absolute GNATprove executable paths. Set `REPS` for repetitions and
`WORKERS` for concurrent trials. Both default to two.

1. Freeze the current sources and generate the alternatives in a copy.
   Run [13,230 checks](tests/check_patterns.adb) on each set of small examples,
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

# Does a range copy need a public model?

**Use the model inside the loop.** Both callers proved with just
`Length` and `Element` in the public interface. Exposing a whole string
model gave them no additional proofs. Inside the provider, reading the
model directly in the loop invariant closed six proofs that reached the
step limit with `Element` and Z3 alone.

## Two comparisons with a shared starting point

[Copy](api/copies.adb) overwrites a range in a bounded buffer by calling
[Replace](api/vectors-updates.ads) once per character. All variants keep
the same delta aggregate contract for `Replace`. The [runner](replay.py)
builds three copies of the sources in scratch.

| Variant | Reads in the loop invariant | What the client gets |
| --- | --- | --- |
| `copy-element` | `Vectors.Element` | Length and element observations |
| `copy-model` (checked in) | `Vectors.Model` indexed at the same positions | Length and element observations |
| `copy-whole` | Same as `copy-model` | Whole-model equality and the links from both observers to the model |

Compare the first two rows to isolate the invariant. Compare the last
two to isolate the public API. The [edits](alternatives.py) touch only
`copies.adb` in the first comparison and only `copies.ads` in the second.
[Copy_Clients](api/copy_clients.adb) stays identical.

## Copying across different index ranges

Copying a source indexed 41 through 43 to destination position 5 writes
positions 5 through 7. At destination position `K`, read source position
`S'First + (K - First)`. Subtracting first keeps the expression safe
even if the source ends at `Positive'Last`. The contract permits a null
source, including at the position just beyond the destination.

After writing position `I`, the loop records unchanged length and this
property over **all** original positions.

```ada
(for all K in 1 .. Length (B'Loop_Entry) =>
   Vectors.Model (B.V) (K)
   = (if K in First .. I
      then S (S'First + (K - First))
      else Vectors.Model (B'Loop_Entry.V) (K)))
```

The alternative changes the two reads to `Vectors.Element (B.V, K)` and
`Vectors.Element (B'Loop_Entry.V, K)`. The [observer contract](api/vectors.ads)
makes these expressions equal to the corresponding model reads. As in
[Fill](REPLACE.md), the difference shows up in preservation of the
invariant. Here each iteration writes a different source position.

## What crosses the package boundary

The [observer-only specification](api/copies.ads) gives the length after
copying and the value at every valid index. The buffer is private.
GNATprove hides its private part from callers, and there is no public
`Copies.Model`. A scratch client calling `Copies.Model` failed to compile
against this specification and compiled against the whole-model variant.

The whole-model postcondition is

```ada
Model (B) = Copy_Models.Updated (Model (B'Old), First, S)
```

It comes with contracts relating `Length` and `Element` to the model.
[Updated](api/copy_models.adb) performs a slice assignment on a ghost
copy of the old string. This handles a subtle edge case. With an empty
prefix, concatenating the prefix and a one-character source indexed at
`Positive'Last` can give an intermediate string starting at that index.
Appending a nonempty suffix then raised `Constraint_Error` in a native
test. Slice assignment retains the original destination bounds.

[Equivalent](api/copy_models.ads) proves both directions for arbitrary
before and after vectors. One assertion separates equality of strings
from the definition of the update. It closed a step limit on FSF 16.2.0.
Neither client imports this package or calls the lemma.

- `Read_Back` copies the source and reads an arbitrary copied index.
  It proves that the index is valid and returns the matching character.
- `Preserve` proves that any old index outside the destination range is
  still valid and has its original value.

Neither client needs an assertion or lemma. As a control, we weakened
the observer postcondition in two scratch copies and proved just
`copy_clients.adb` on FSF 16.1.0. Keeping length and the copied values
left only `Preserve` open. Keeping length and the untouched positions
left only `Read_Back` open. Each caller depends on the corresponding
part of the public contract.

This comparison covers single-position queries. A client comparing two
entire buffers may place different demands on the API.

## Proof results on 2026-12-17

With [Z3 and cvc5](api.gpr), all 30 cold trials proved. The observer
variants proved 124 checks each and the whole-model variant proved 126.
Each had 18 checks in the two clients. The difference was in the provider.

With **Z3 alone** the table shows checks proved per run. Two repetitions
agreed in every cell. Only preservation of the quantified invariant in
`Copies.Copy` hit the step limit. The clients and the independent
equivalence proof still proved in those runs.

| GNATprove | `copy-element` | `copy-model` | `copy-whole` |
| --- | ---: | ---: | ---: |
| FSF 15.0 | 124/124 | 124/124 | 126/126 |
| FSF 16.1.0 | 124/124 | 124/124 | 126/126 |
| FSF 16.2.0 | 123/124 | 124/124 | 126/126 |
| Pro 27.1rc (20261210) | 123/124 | 124/124 | 126/126 |
| Pro 28.0w (20261215) | 123/124 | 124/124 | 126/126 |

## Timing and machine load

Three additional FSF 16.1.0 rounds ran serially on an AMD Ryzen 9 3950X.
Concurrent Lean jobs were active. We sampled Linux CPU counters about
every 100 ms and subtracted the CPU time charged to each GNATprove
invocation. Estimated other activity averaged between 11.2 and 19.6
logical CPUs out of 32 per sample. We excluded these samples from speed
comparisons. The proof table above uses step limits and check outcomes.
No proof timed out.

After the parallel jobs stopped, we repeated the three rounds on the same
host with one worker, four proof jobs and fresh directories. The five
one-second samples before the session all showed less than one logical
CPU busy. Estimated other activity during proofs averaged 1.68 to 2.22
logical CPUs per invocation. The first two variants had overlapping
ranges. The whole-model API took longer in all three rounds.

| FSF 16.1.0 | Wall seconds, median (range) | CPU seconds, median (range) |
| --- | ---: | ---: |
| `copy-element` | 5.842 (5.804–6.063) | 10.754 (10.692–10.947) |
| `copy-model` | 5.844 (5.837–5.954) | 10.773 (10.744–10.989) |
| `copy-whole` | 6.473 (6.469–6.483) | 11.567 (11.542–11.602) |

These samples cover the full proof invocation, including the shared
units. They do not isolate the cost of the two extra checks.

## Replay

Use the [common setup](README.md#replay) and run from this directory.

```sh
make replay-copy
make replay-copy OPTIONS=--api-z3
```

Both commands use four proof jobs, a 5,000-step budget and a ten-second
timeout. The second exits nonzero on the three affected installations.
All API checks must prove for a run to pass. To measure proof time on
an idle host, run `make replay-copy WORKERS=1 REPS=3` and check
`timings.md`. The runner records process timings. Monitor other work on
the host separately.

The [native test](tests/check_copies.adb) runs 2,782 checks per variant
with assertions enabled. It covers every fitting position and count for
destination lengths zero through eight, source slices starting at 41,
a source ending at `Positive'Last`, and a full 100-character destination.

# spark_diff

`spark-diff` renders a sequence diff as a unified patch. `spark-merge` combines
three byte buffers using proved line alignment, conflict resolution and rendering.

## Two-way diff theorems

`src/spark_diffs.ads` instantiates the generic in
`../../experiments/sequence_diff/src/` with natural line IDs, and the proof goes past run-time safety to
two functional results:

- **Roundtrip.** `Apply (S (1 .. Last), A) = B` for every script `Diff`
  returns — including the whole-sequence replacement it falls back to when the
  distance budget is exhausted.
- **Minimality.** When `Diff` sets `Minimal`, `Lemma_Minimal` proves no valid
  script for the same inputs has fewer insertions and deletions, against an
  arbitrary competitor that need not come from this implementation.

There are no assumed lemmas, imported axioms, suppressed checks or unproved
bodies. A change to the Myers search, the certificate or the script
representation is a change to these theorems; re-prove rather than re-test.
`docs/minimality.md` carries the proof argument — keep it in step with the code.

The converse claim — that *every* within-budget optimum is certified — is
**tested, not proved**, against an independent dynamic-programming oracle. Do
not write it up as proved.

The CLI's `--minimal` mode uses `Line_Shortest_Scripts.Optimal_Script` and switches
to Hirschberg past the trace budget. Its proof establishes
an unconditional minimum edit cost. The fallback below belongs to budgeted mode.

## The fallback is not a failure path

Budget exhaustion or a rejected candidate yields all deletions followed by all
insertions, with the same proved roundtrip and `Minimal = False`. A rejected
certificate does **not** trigger the fallback: the accepted script is returned
unchanged and only the optimality claim is withheld. Keep those two outcomes
distinct.

## Three-way merge

Keep `Text_Merges.Merge`'s byte-level postcondition and the cut policy in
`Merge_Cuts.Model` in sync. Equal hashes alone never authorize a kept pair.
The positions on the two sides of a base gap distinguish insertion from
replacement. The independent edit-overlap oracle exercises that distinction
and permits ties when repeated lines admit several longest alignments.

`cli/merge_analysis.adb` explores pairs of optimal alignments in ordinary
Ada. Keep the rank and prefix arguments in
[the study](../../experiments/sequence_diff/MERGE.md) current. Check
classification, pair counts and witnesses against the independent oracle
with `MERGE_EXHAUSTIVE=1 python3 tests/test_merge.py` after a release build.
A limit must never produce a partial classification.

## Where SPARK stops

`Text_Lines` splits byte lines, and `Line_Interning` proves that names are equal
if and only if the full line bytes are equal, including their terminators.
Its representative is the first occurrence across old then new lines. Hash
collisions are covered by the proof and forced by `test_interning`.

`Diff_Hunks.Mark` proves selection of exactly the edit rows and requested
context; `Group` proves their maximal, ordered, nonoverlapping partition. The
CLI uses that plan. Keep the independent exhaustive context oracle in
`test_hunks` when changing it.

File I/O, option handling, allocation and serializing layout proposals live in `cli/`. The final renderer in `src/` checks every proposal against both file
buffers. Keep the independent grammar in `Unified_Rules` and the actual calls
to `Render` and `Apply` in `Lemma_Roundtrip`. An invalid layout exercises
the proved whole-file replacement. Test that path by feeding the renderer a
malformed patch or a valid patch for the wrong target.

The library performs no I/O. Line interning owns and frees its SPARK scratch
arrays on the heap so its line count does not consume the process stack.
The CLI heap-allocates its line and script buffers and the default engine's bounded search workspace.
Keep `spark-diff` free of Ada tasks. On GNAT Pro 28.0w the tasking runtime
waits 10 ms at shutdown even for `--help`. Use heap scratch space for
large inputs and keep the large-input regressions in `test_cli.py`.
Exact Myers bounds its rolling row by the search depth and allocates
its traceback grid on the heap. An explicit depth overrides the adaptive
policy, including its memory budget.

Directory application plans every file with the same strict applicator before
opening any staging files. Keep Git header decoding in `cli/git_patches.adb`
and descriptor-relative publication in `cli/patch_files.c`. Test a late
rejection and a publication rollback when changing that boundary.

## Build, test, prove

```sh
make build            # library, CLI, tests
make test             # core suite, then the CLI suite
make test-contracts   # the same with library runtime contracts enabled
make flow
make prove            # --level=2, cvc5 and z3
```

`Prove` sets `--warnings=error` and `--checks-as-errors=on`, so anything
outstanding fails the run. Check the instance analysis in the generated proof summary.

The CLI tests apply generated diffs with both GNU `patch --fuzz=0` and `git
apply`, so byte fidelity is checked against real consumers rather than against
this project's own renderer.

## Dependencies

The Myers implementation lives in [sequence_diff](../../experiments/sequence_diff/).

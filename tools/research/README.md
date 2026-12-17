# Comparing GNATprove releases

From the repository root, run `make -C tools/research`. This checks the
harnesses, runs the eight suites in sequence and prints the output directory.
Use a full clone on Linux, Python 3.11+, GNAT with C support, GPRbuild,
GNU objdump and one or more GNATprove distributions with bundled solvers
and runtime. Keep the native compiler fixed across a comparison.

| Suite | Study |
| --- | --- |
| replay | [Count and the control with one invariant removed](../../experiments/proof_frontiers/RESULTS.md) |
| widths | [Block sizes and vectorization](../../experiments/proof_frontiers/WIDTHS.md) |
| search | [Block sizes and removable bounds](../../experiments/proof_frontiers/SEARCH.md) |
| cases | [Distance, common prefix and digit count](../../experiments/proof_frontiers/CASES.md) |
| patterns | [Eleven proof techniques and six vector API studies](../../experiments/proof_patterns/README.md) |
| arithmetic | [Grouping division and multiplication](../../experiments/proof_frontiers/ARITHMETIC.md) |
| forms | [Six rewrites of a first-match search](../../experiments/proof_frontiers/FORMS.md) |
| guidance | [Invariant subsets and interactive Fast_Strings frontiers](../../experiments/proof_frontiers/GUIDANCE.md) |

Use `--only scans` for [byte Reverse_Find and ASCII_Prefix](../../experiments/proof_frontiers/GUIDANCE.md#reverse_find-and-ascii_prefix)
or `--only utf8-search` for [Is_UTF8 and substring search](../../experiments/proof_frontiers/GUIDANCE.md#is_utf8-and-substring-search).
These write to `scans/` and `utf8-search/` respectively. The default run
includes each once within `guidance`. ASCII_Prefix and Is_UTF8 use Z3,
with separate Alt-Ergo controls for ASCII_Prefix. Other timings in
`guidance` use Alt-Ergo.
The timing report groups only operations measured with the same solver.

The guidance suite uses `WORKERS` for discovery and runs its timing
repetitions serially. For fresh measurements with a parallel search,
use `make -C tools/research REPS=3 OPTIONS="--only guidance --fresh"`.
The index includes discovery and validation trials. Only the repeated
isolated proofs enter `timings.md`. Open `guidance/guidance.html` locally
for the chart.

## Adding a release

By default the runner uses `gnatprove` on PATH. Set `PROVERS` in the ignored
`tools/research/local.mk` to the space-separated absolute executable paths
in comparison order. Append a new executable and run the same command.
The runner identifies each installation on every invocation, so a new
build installed at an existing path gets its own results.

To include the older FSF distribution, put its executable first. The
`sparkfsf-15.1.0-1` installation reports **FSF 15.0** for GNATprove and
15.1.0 for the bundled GCC. The tables use GNATprove's label. This version
reports individual Why3 attempts. The runner recognizes explicit step
limits and timeouts. An unrecognized prover answer stays `unknown` and
cannot establish a gain or regression in the Count search. These trials
will run again on subsequent comparisons, even with unchanged inputs.

If an earlier installation is gone, set `PREVIOUS_RUN` to the absolute
directory containing its `index.md` and `NEW_GNATPROVE` to the new executable.

```sh
make -C tools/research PROVERS="$NEW_GNATPROVE" OPTIONS="--baseline $PREVIOUS_RUN"
```

The baseline supplies the old installation identities for each selected
suite. The runner looks up the latest compatible observations in the same
store. Keep any still available installations in `PROVERS` so the runner
can retry inconclusive trials. For an archived installation, missing
evidence makes the comparison incomplete and the command exits nonzero.
An executable that replaced it cannot fill that gap.

## Comparing end-to-end time

Select the studies of interest with `--only`. The `time` target runs
three fresh repetitions with one concurrent trial on live installations.
Each suite keeps its normal GNATprove job count. Use a quiet machine.

```sh
make -C tools/research time OPTIONS="--only forms --only patterns"
```

The timer covers one GNATprove invocation from launch to exit, including
project processing, flow analysis, translation, prover work and reporting.
Wall time uses a monotonic clock. CPU time adds the user and system time
Linux charges to the process and its waited-for children via `wait4`.
Multiple jobs can reduce wall time while increasing CPU time. Source
generation, native testing and parsing the report are outside the timer.

For each profile, the comparison includes only bodies proved in every
repetition on every release. It sums their times within each repetition
and reports the median and range of those sums. The set can shrink when
you add a release. Check the individual rows before comparing two runs.
The `forms` suite also times separate `--mode=flow` invocations. These
include startup and omit VC generation. Subtracting this time from a
full run would not isolate solver time.

Use `python3 tools/research/timings.py "$SUITE_DIR"` to summarize an
existing suite directory with a `results.json`. Concurrent and reused
measurements remain visible by body and are excluded from release totals.

## Reading a run

Open `index.md` for links and counts of new, reused and missing proof
trials, excluding installation smoke tests. Each suite writes `run.log`,
`results.md`, `timings.md` and `results.json`. A completed experiment can include open
checks. Read its table for the proof outcomes. The JSON records the
individual measurements, source identities, commands and provenance.
Reused proof times come from the original measurements. The runner
always rebuilds, tests and measures the native workloads in the new run.

By default the store is `$XDG_STATE_HOME/spark-world/research`, falling
back to `~/.local/state/spark-world/research`. Use `--store` to choose
another directory outside Git. Keep both `history.sqlite3` and the run
directories. The database indexes observations and retains compressed
proof reports and logs for reuse. The directories include the generated
source, native builds and detailed outputs.

The project-local replay commands still run cold in temporary directories.
To import a trusted local result from one of those commands, set
`OLD_SUITE` to the directory containing `results.json` and its raw trial
directories. This command only imports results. Repeat `--seed` to import
more suites in one invocation.

```sh
python3 tools/research/run.py --seed "$OLD_SUITE"
```

## Checking reuse

Each lookup matches the Ada and GPR input hashes, proof switches,
repetition, host identification and tool identity. The latter includes
version output and hashes of GNATprove, gnat2why, gnatwhy3, the bundled
solvers and the runtime's system.ads. Smoke tests have repetition zero.
The current suite validates the saved raw reports again, including which
bodies and obligations were analyzed. Only passes and open checks that
hit the step limit are eligible. Timeouts, missing reports and tool errors
require a new trial. Cold trials use fresh directories with
`GNATPROVE_CACHE` unset.

In a clean store, `--only patterns` with `REPS=1` gave the following counts
for the guided and alternative packages before adding the API studies.
The current suite also runs three Push, two Replace, three Copy, two Reverse,
two sorted vector, two bounded append and three focused prefix trials
per release and repetition. These trials are independent of `--field-steps`.

| Change | New | Reused |
| --- | ---: | ---: |
| FSF 16.1 | 2 | 0 |
| Include 16.1 via `--baseline` and add FSF 16.2 | 2 | 2 |
| Repeat with both live installations | 0 | 4 |
| Raise `--field-steps` from 2500 to 10000 on both | 4 | 0 |
| Force `--fresh` on 16.1 alone | 2 | 0 |

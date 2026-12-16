# Comparing GNATprove releases

From the repository root, run `make -C tools/research`. This checks the
harnesses, runs the six suites in sequence and prints the output directory.
Use a full clone on Linux, Python 3.11+, GNAT with C support, GPRbuild,
GNU objdump and one or more GNATprove distributions with bundled solvers
and runtime. Keep the native compiler fixed across a comparison.

| Suite | Study |
| --- | --- |
| replay | [Count and the control with one invariant removed](../../experiments/proof_frontiers/RESULTS.md) |
| widths | [Block sizes and vectorization](../../experiments/proof_frontiers/WIDTHS.md) |
| search | [Block sizes and removable bounds](../../experiments/proof_frontiers/SEARCH.md) |
| cases | [Distance, common prefix and digit count](../../experiments/proof_frontiers/CASES.md) |
| patterns | [Five proof techniques](../../experiments/proof_patterns/README.md) |
| arithmetic | [Grouping division and multiplication](../../experiments/proof_frontiers/ARITHMETIC.md) |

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

To select studies, repeat `--only`. To measure proof CPU time afresh on a
quiet machine, use `--fresh` with live installations and one worker.

```sh
make -C tools/research OPTIONS="--only patterns --only arithmetic"
make -C tools/research WORKERS=1 REPS=2 OPTIONS="--only arithmetic --fresh"
```

## Reading a run

Open `index.md` for links and counts of new, reused and missing proof
trials, excluding installation smoke tests. Each suite writes `run.log`,
`results.md` and `results.json`. A completed experiment can include open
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
for the guided and alternative packages.

| Change | New | Reused |
| --- | ---: | ---: |
| FSF 16.1 | 2 | 0 |
| Include 16.1 via `--baseline` and add FSF 16.2 | 2 | 2 |
| Repeat with both live installations | 0 | 4 |
| Raise `--field-steps` from 2500 to 10000 on both | 4 | 0 |
| Force `--fresh` on 16.1 alone | 2 | 0 |

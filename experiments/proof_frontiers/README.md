# Proof frontiers

- [Minimize Fast_Strings invariants and compare proof costs](GUIDANCE.md)
  with `make guidance`. Use `make scans` for byte Reverse_Find and
  ASCII_Prefix or `make utf8-search` for Is_UTF8 and both substring
  searches. [Open the plot](guidance.html) locally.
- [Compare six first-match rewrites](FORMS.md) with `make forms`.
- [Regroup division and multiplication](ARITHMETIC.md) with `make arithmetic`.
- [Search block widths and removable invariants](SEARCH.md) with `make search`.
- [Compare two implementations of three more operations](CASES.md) with
  `make cases`. Each pair shares one specification.
- [Replay the original Count study](RESULTS.md) with `make replay` or
  [compare vectorization](WIDTHS.md) with `make widths`.

## Which byte counter can we afford to prove?

This is the first case in the [research plan](../../docs/RESEARCH.md).
It compares two implementations of [Fast_Strings.Count](../../libs/fast_strings/src/fast_strings.ads)
under the same functional contract. See the [measured results](RESULTS.md).

| Body | Algorithm | Proof guidance in the body |
| --- | --- | --- |
| simple | Accumulate in a 32-bit modular variable | One loop invariant |
| block | Widen an 8-bit subtotal every 224 bytes, then handle the tail | Five invariants, a loop variant and a helper contract |
| omit | Same code as block, with the subtotal bound removed | Four invariants, a loop variant and a helper contract |

The third body tests the proof harness. It is excluded from timing because
it changes only a proof annotation.

## Replay

For incremental release comparisons use the [shared runner](../../tools/research/README.md).
For end-to-end timing, run `make -C tools/research time OPTIONS="--only forms"`
from the repository root. Each suite reports wall time and CPU time.
The commands below run fresh proofs.

Use a full Git clone on Linux, Python 3.11+, GNAT with C support, GPRbuild
and a GNATprove distribution with its bundled runtime and solvers. Run from
this directory.

```sh
make replay
```

By default the command uses `gnatprove` on PATH. To compare installations,
set `PROVERS` in an ignored `local.mk` to a space-separated list of absolute
GNATprove executable paths. Each installation is identified by its own
version output and binary hashes. The compiler used for benchmarking
stays fixed. The project has no SPARKlib dependency.

`make replay` runs the following steps in a fresh temporary directory.
Set `TMPDIR` to retain results on a persistent filesystem outside Git.

1. Extract the library, projects, tests, benchmark and testing support from
   `dcbe2de`. Replace only Count for each variant. The simple body comes
   from `0d8e5a7`. Run the native library tests for all three.
2. Run the original native benchmark five times per executable body,
   alternating their order. Capture the FREQUENCY rows before any proof
   jobs start. Each row times a warm string with one match per eight bytes.
3. Smoke-test each installation on the simple body. Run the full isolated
   proof twice per body and setting. Compare the project's level 2 with
   Alt-Ergo alone at 3,000, 5,000, 7,000 and 10,000 steps, a five-second
   timeout and counterexamples disabled. Use fresh object directories,
   unset `GNATPROVE_CACHE` and select the installation's GPR project path.

`REPS` sets the proof repetitions. `WORKERS` controls simultaneous trials
(default three, each with `-j2`). Use one worker for timing comparisons.
`make build`, `make test`, `make bench`, `make flow` and `make prove` run
subsets. The test target also runs the Python regression tests.

## Reading a run

The command prints the output directory. Start with `results.md`.
`results.json` records the host, revision, tool identities, inputs, commands,
samples and individual failed checks. Each proof directory contains the
sources, log and GNATprove reports. The Linux wait4 measurements give elapsed
and charged CPU seconds and peak RSS in KiB for the largest process. Peak
RSS does not sum concurrent processes.

The proof project extracts Count, its nested helper when present and the
recursive ghost Prefix_Count. It preserves SPARK_Mode, Pure and
Always_Terminates. The harness accepts only the fixed Git inputs and the
reviewed body transformations in `count.py`. The same Count body goes into
the native build. The proof claim covers this extracted package. It does
not extend to the rest of the library, compiler, drivers or Python harness.

A successful caller-only proof can omit the body of Tally. The runner
checks the analyzed entities and required checks in the unit's `.spark`
file, including preservation of the remaining invariant in omit. It rejects
skipped analysis, assumptions, justified checks and inconsistent exits.

An unsupported installation, tool or coverage error, failed native test,
flow failure or open level-2 check in simple or block fails the command.
Budget exhaustion and open checks in omit remain visible measurements.
A future prover may legitimately prove omit.

## Block width study

`make widths` runs the [first vectorization experiment](WIDTHS.md).
It compares simple, block128 and block. Only the block width and its comment
change between the two blocked bodies. This target also needs GNU objdump.
It keeps the original benchmark's Measure procedure and restricts the
driver to counting, adding sizes around both block boundaries. Tests run
with GCC vectorization enabled and disabled. Look in each variant's
`tests-native.log` for GCC's vectorization report and `count-*.asm` for
the corresponding machine code.

The generated Markdown groups proof settings by the variants that passed
every repetition. For each input size the native frontier minimizes median
time and number of loop invariants in the isolated body. Here the two
blocked variants share the same helper contract and loop variant, so
counting those as well would give the same ordering. Ties are retained.
This comparison uses the observed medians without a noise threshold.

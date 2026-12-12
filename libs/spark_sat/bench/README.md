# AdaSAT comparison

Run `make bench` in `libs/spark_sat` on Linux with Python 3 and a matching
[AdaSAT](https://github.com/AdaCore/AdaSAT) source tree. Put the directory
containing `adasat.gpr` on `GPR_PROJECT_PATH`. The benchmark alone imports
AdaSAT. Both solvers use their normal release settings. This library uses
`-O2` with runtime checks and AdaSAT's `prod` profile can use different
optimization and checking switches.

Each case has a SAT and an UNSAT variant. A cycle is two-colourable exactly
when its length is even. Assigning pigeons to holes without sharing requires
at least as many holes as pigeons. The Python driver classifies both seeded
random 3-SAT instances independently by recursive search. It also validates
each SAT model against the generated clauses before accepting a sample.

The driver alternates solver order for five trials and prints medians.
After building, run `python3 bench/compare.py --repeats 9` for a longer
sample. Use an idle machine, especially for sub-millisecond solves.

- Each sample runs one solver in a fresh process on the same DIMACS bytes.
  File reading and model output are outside the timers.
- `parse_ms` measures the common DIMACS parser. `setup_ms` includes building
  AdaSAT's native formula without simplification. The parser already produces
  the arrays that SPARK SAT accepts.
- `solve_ms` measures only the call to `SAT.Solve` or
  `AdaSAT.Helpers.DPLL_Solve`. The latter takes ownership of its input and
  frees it during the call.
- `peak_KiB` is the process high-water mark from Linux `/proc/self/status`
  after solving. It includes the runtime, input and parser buffers. AdaSAT's
  process also holds its native representation.

To add two build scheduling problems, run
`python3 bench/compare.py --workspace --repeats 11` after `make bench`.
This needs Git and Python 3.11. It uses the declaration reader from
[spark-impact](../../../apps/spark_impact/README.md) on the current
repository's HEAD. Record the revision when comparing results.

Each component takes one round and can use its own worker. Every dependency
must precede its consumer. A variable represents a component running in a
particular round. Clauses assign exactly one round per component and rule
out invalid orders. The longest dependency path gives an independent
optimum. Scheduling each component at its depth achieves that bound.
The benchmark tests the optimum and one round less.

# Differential tests and scheduling

Run `make differential` and `make bench` in `apps/smt_cli` with Python 3,
Z3 and cvc5 on PATH. The scripts accept executable overrides through
`SMT_BIN`, `Z3` and `CVC5`.

The differential suite generates 48 formulas per logic with a fixed seed.
It checks both the default and `--lazy` modes against the same oracles.
Each Boolean operation combines the sets of assignments that satisfy its
operands. Every solver must return the expected decision. For SAT, the
values it returns must belong to the final set.

- QF_IDL bounds three integer variables to 0 through 3, giving 64 assignments.
- QF_UF enumerates the 203 partitions of six names and retains the 151
  consistent with three applications of a binary function. These are all
  possible equality patterns because an interpretation can choose any
  result for the remaining argument pairs. The test compares classes by
  equality, so different solvers may name them differently.

Two further contradictions require explanations wider than the solver's
learned clause limit. One closes a strict integer cycle. The other makes
two endpoints of an equality chain distinct.

The benchmark schedules jobs on two machines. Each job needs one to three
time units on A, then one on B. Jobs can start at time zero and may wait
between stages. Pairwise disjunctions allow either processing order on
each machine while excluding overlaps. The durations on A sum to a lower
bound for the completion of the last A stage. One more time unit is
necessary and sufficient for the last B stage, as B can keep up with A.
Each size tests that deadline and one unit less.

For a longer run after building, use
`python3 bench/schedule.py --jobs 1 3 4 5 --repeats 9`. The benchmark
rotates the order of the solvers between repetitions. Add `--include-lazy`
to measure the cost of postponing theory checks. Start with small sizes
such as `--jobs 1 3` for this option. It reports
median wall time in milliseconds for a fresh process reading the same
SMT-LIB bytes from stdin. This includes startup, parsing, solving and
output. The one-job case helps gauge startup costs. A wrong answer,
error or timeout fails the run.

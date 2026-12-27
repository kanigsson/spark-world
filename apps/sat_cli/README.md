# spark-sat

Solve one [DIMACS CNF](../../libs/spark_sat/DIMACS.md) formula from a file or
standard input. Build with `make build` in this directory.

```sh
bin/spark-sat instance.cnf
printf 'p cnf 2 2\n1 0\n-1 -2 0\n' | bin/spark-sat
```

The second command prints the unique model.

```text
s SATISFIABLE
v 1 -2 0
```

The exit code is **10** for SAT and **20** for UNSAT. A SAT result includes
all declared variables in order, even unused ones. Positive numbers mean
true and negative numbers mean false. The last `v` line ends in zero.
An UNSAT result prints only `s UNSATISFIABLE`. Invalid input and detected
resource errors are failures (exit 1). Check the exit code before using the output.

`spark-sat [--reference|--external] [FILE|-]` defaults to standard input. Use
`--reference` for exhaustive search on small formulas. It can take exponential
time and quadratic stack space. The CLI buffers the entire input.
Actual instance sizes must fit in memory and within the limits of the
[SAT library](../../libs/spark_sat/README.md).

Use `--external` to [check a model or LRAT refutation](../../libs/solver_io/README.md).
If the producer fails or the evidence is rejected, the CLI prints
`s UNKNOWN` and exits 0. Only exits 10 and 20 carry decisions.

## Checks

`make test` compares both solvers with independent Python truth tables.
It enumerates all 512 subsets of the nine canonical clauses over two
variables and exercises random formulas through seven variables. Each SAT
model is checked against the original clauses. The tests also cover malformed
input and the command-line protocol. `make test-contracts` runs the suite
with assertions enabled.

`make prove` and `make flow` run the library checks for parsing and solving.
Argument handling, byte I/O, buffer allocation, invocation and rendering
are ordinary Ada outside the proof.

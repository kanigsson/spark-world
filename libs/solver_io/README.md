# External search with checked answers

The optional `--external` mode runs a separate proof producer. The client
only uses a verdict if a SPARK validator accepts it for the original input.
The built-in solvers remain the default.

## Try it

Build from the repository root. Put Python 3, GNU `timeout`, CaDiCaL
with text LRAT support and, for SMT, Z3 on PATH. The producer uses the
Python standard library. The measured versions were CaDiCaL 3.0.1 and
Z3 4.15.4. The adapter creates a temporary file in the working directory.

```sh
make -C libs/solver_io build
export SPARK_PROVER="$PWD/libs/solver_io/spark-prover"
printf 'p cnf 1 2\n1 0\n-1 0\n' | apps/sat_cli/bin/spark-sat --external
apps/smt_cli/bin/spark-smt --external <<'SMT'
(set-logic QF_IDL)
(declare-const x Int)
(declare-const y Int)
(declare-const z Int)
(assert (< x y))
(assert (< y z))
(check-sat)
(get-value (x y z))
(assert (< z x))
(check-sat)
SMT
```

The SAT example exits 20. The SMT example returns a model and then
refutes a strict cycle. Set `CADICAL` and `Z3` to override the executables.
`SPARK_PROVER` defaults to `spark-prover` on PATH. `SPARK_PROVER_TIMEOUT`
sets the GNU timeout duration per invocation (default 30 seconds).
`SPARK_PROVER_STATS=1` writes timing and size counters to stderr.

## What gets checked

* **SAT** uses CaDiCaL with `--plain --lrat --no-binary`. A model must
  satisfy the original clauses. For UNSAT the producer discards deletions
  and packs LRAT additions. [SAT.Proofs](../../libs/spark_sat/src/sat-proofs.ads)
  replays positive hints against earlier clauses. Each hint must force one
  distinct literal, except the last which must yield a conflict. The last
  addition must be empty. An empty input clause can itself be cited as the
  conflict. RAT, fresh variables and nonconsecutive addition IDs are unsupported.
* **SMT** uses a lazy DPLL(T) producer. One Z3 process proposes a Boolean
  model. A second checks the selected theory literals under assumptions.
  Each unsatisfiable core proposes a blocking clause. Once the Boolean
  problem becomes inconsistent, CaDiCaL supplies LRAT for the original CNF
  plus those clauses. [The SMT validators](../../libs/spark_smt/README.md)
  check the original prefix, refute each lemma's negation independently
  and validate the LRAT proof. They reconstruct integer values or a
  congruent partition for SAT. This certificate format covers the client's
  separate QF_IDL and QF_UF logics. It requires no native Z3 proof parser.
* **BMC** checks each depth against a formula rebuilt from the circuit.
  The driver stops at the first unknown or counterexample.

These are soundness guarantees for accepted results. A missing, invalid,
unsupported or timed-out answer yields unknown. There is no fallback.
The producer can lose answers. Parsing, process management and reporting
are ordinary code. The proofs start with valid typed arrays or a circuit.
In particular SMT-LIB lowering, the Ada extractor, and the CLI loop over
depths remain trusted. Proof assumes sufficient memory, including stack
for two marks per variable and SMT work arrays. The adapter caps proof
literals, hints and steps at 2²⁴−1 each and keeps all additions in memory.
Use trusted executables on the host. Logical checking provides no OS isolation.

## Adapter protocol

The executable gets a single file name and replaces the request with a
reply, exiting zero on success. The request starts with variable and clause
counts, then one zero-terminated clause per line. An optional `theory`
line introduces `idl N` (node count) followed by triples X Y bound, or
`uf N` followed by N term rows (symbol and arguments), then equality
pairs. Theory rows number atoms from one, before the Boolean auxiliaries.

Replies are whitespace-separated integers. A model is 10 followed by one
signed literal per variable in order and a zero. A refutation starts with
20, lemma count, lemma literal count, addition literal count, step count
and hint count. Each theory lemma has its length then its literals.
The remaining four arrays are the added literals, cumulative literal ends,
positive hint IDs and cumulative hint ends. Clause numbers start at one,
in order of input, lemmas and additions. See the [producer](spark-prover)
and [rejection tests](tests/failures.py).

## Reproduce

`make -C libs/solver_io test` runs malformed producer tests, SAT truth
tables, SMT finite oracles and small circuit checks. `test-contracts`
exercises assertion builds. `flow` and `prove` delegate to all three cores.

`make -C libs/solver_io bench` compares the built-in solver, checked
external mode and direct CaDiCaL or Z3. It uses satisfiable and impossible
pigeonhole instances in CNF and EUF and two-machine IDL schedules.
To include queue circuits, first generate each using the
[spark-check setup](../../experiments/spark_check/README.md).

```sh
d=$(mktemp -d)
for n in 2 3 4; do
  make -C experiments/spark_check check \
    ARGS="examples/queue.toml --capacity $n --calls 1 --out $d/queue$n"
done
make -C libs/solver_io bench ARGS="--queues $d/queue*/model.aag"
```

The same circuit is unrolled for 3, 6 and 8 calls. Timings exclude
extraction. Each row gives independent medians of three fresh processes
with a five-second limit per process. A timeout ends repetitions for that
row. Wall time includes startup, parsing and I/O. Solve time covers
the producer's search including solver startup and proof generation,
before LRAT packing. Check time measures the validator calls after reply
parsing. BMC sums counters across depths. Linux wait4 reports the largest
individual process RSS in KiB, including inherited memory at launch.
The two byte counts cover raw text LRAT and the entire packed reply.

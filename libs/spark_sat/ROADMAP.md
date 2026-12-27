# Roadmap

## Checked refutations from an external solver

Implemented in [SAT.Proofs](src/sat-proofs.ads). The original solvers
remain available. The [producer and benchmark](../../libs/solver_io/README.md)
serve spark-sat, spark-smt and spark-bmc, including spark-check via BMC.

### Contract

`Refuted (L, E, N, Proof)` requires only a valid input formula. A true
result implies `not Has_Model (L, E, N)`. `Accepted` also handles models
and establishes `SAT.Correct` on success. The certificate stores the
addition literals and cumulative clause ends, then hint IDs and cumulative
hint ends. Each step gets a new stamp in a signed literal table, so it
does not need to clear the propagation trail.

### Proof format

Use LRAT restricted to reverse unit propagation (RUP). Each step gives a
clause and hints, the earlier clauses that justify it. For example:

```
1:  x or  y      input
2:  x or !y      input
3: !x or  y      input
4: !x or !y      input
5:  x            hints 1 2
6:  (empty)      hints 5 3 4
```

To check a step, assume every literal of the new clause is false and visit
the hints in order. Each must force one literal or be violated. A violated
hint completes the step. Reject the proof on any other hint, or if the hints
run out first. Accept once the empty clause is derived. The adapter ignores
deletions. Keeping the old premises costs memory but preserves soundness.

Reject RAT steps. They preserve satisfiability but can exclude a particular
model, which breaks the invariant below. The external solver must run with
any technique that needs them, or that introduces new variables, disabled.

### Soundness argument

Fix the ghost assignment `M = Example (Literals, Ends, Variables)`. The main
loop invariant is: if `M` satisfies the input, it satisfies every clause in
the database.

1. The database starts as the input formula.
2. An accepted step adds a clause implied by the database, so `M` satisfies
   it too.
3. No assignment satisfies the empty clause. Deriving it shows that `M`
   does not satisfy the input, which is `not Has_Model`.

`SAT.Solve` already uses the same witness argument for learned clauses.

### Trust boundary

The checker reads the caller's original arrays, never the file sent to the
solver. Bugs in the solver, the DIMACS writer or the proof parser can lose
an answer but cannot cause a false acceptance. A crash, a timeout, a missing
proof and a rejected proof must all be reported as unknown, never as UNSAT.

GNATprove, the compiler and the hardware remain trusted, as does the
translation of the original question into a formula. spark-bmc proves its
encoding. The Ada extractor in spark-check stays trusted.

Not every valid proof has to be accepted. Test that property against real
solver output and document the limits.

### Measurement and remaining work

The [benchmark](../../libs/solver_io/bench.py) compares native and checked
search on the same inputs and records search, checking, proof sizes and RSS.
Remaining costs include text proof conversion, keeping deleted clauses,
and launching a process per depth. The SMT extension checks theory lemmas
with the existing proved probes. It can spend many rounds finding cores
one at a time.

### Follow-up: unbounded safety

Bounded model checking only covers a given depth. Let an untrusted tool
propose an inductive invariant for the circuit, then check three refutations:

- No initial state violates the invariant.
- No transition leads from a state inside the invariant to one outside it.
- No state inside the invariant raises the bad signal.

Together they establish safety at every depth. The argument linking them
to `BMC.Reachable` needs its own proof and belongs in spark-bmc. It would
let spark-check rule out failing call sequences of any length for a finite
API, subject to its extractor and environment assumptions.

### Prior work

Verified LRAT checkers exist in ACL2, CakeML and Lean. The questions here
are how much proof guidance the checker needs in SPARK, and how far it
extends the bounded API search.

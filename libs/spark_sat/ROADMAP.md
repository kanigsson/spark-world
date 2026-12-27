# Roadmap

## Checked refutations from an external solver

Status: proposed. Nothing here is implemented.

Let a fast, untrusted SAT solver do the search and prove only a small
checker for its answer. [spark-bmc](../../apps/spark_bmc/README.md) and
[spark-check](../../experiments/spark_check/README.md) could then try larger
instances with the same guarantee on every accepted result. `SAT.Solve`
stays as the self-contained solver.

### Contract

An UNSAT answer comes with a proof, a list of derived clauses. The checker
either accepts it or says nothing about the formula:

```ada
procedure Check_Refutation
  (Literals  : Literal_Array;
   Ends      : End_Array;
   Variables : Natural;
   Proof     : Step_Array;
   Accepted  : out Boolean)
with
  Pre  => Valid (Variables, Literals, Ends),
  Post => (if Accepted then not Has_Model (Literals, Ends, Variables));
```

This is the UNSAT half of `SAT.Correct`, and `SAT.Completeness` extends it
to any assignment. The proof array is arbitrary input, so malformed steps
must be rejected without a run-time error. `Step_Array` is a placeholder.
Its representation is still open.

A SAT answer needs no proof. Evaluate `Satisfies` on the returned model.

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
run out first. Accept once the empty clause is derived. Deleting a clause
only removes a premise, so deletion steps are sound and save memory.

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

### Plan

1. **Find out whether the solver is the bottleneck.** Dump formulas from
   spark-check at growing capacities and depths. Time `SAT.Solve` and an
   external solver such as CaDiCaL on the same files. Stop here if larger
   instances mainly fail in extraction or at the limit of 65,536 cells in
   `BMC`.
2. **Prove the checker.** Start with in-memory steps and no parser. Test
   valid proofs, and mutate hints, literals and clause numbers.
   Compare accepted formulas with `SAT.Reference` on small inputs.
3. **Connect a client.** Add a proof parser, and an optional external solver
   to spark-bmc. Its `Check` has only a Boolean result today, so the new path
   needs an explicit unknown outcome. Keep process handling outside this
   library.
4. **Measure.** Record solving time, proof size, checking time and peak
   memory on the spark-check examples. Compare with step 1.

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

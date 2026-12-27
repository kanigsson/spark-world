# spark_sat

A SPARK solver for Boolean formulas in conjunctive normal form (CNF).
Use one-based arrays. Variable numbers start at one, a negative literal
means negation and each entry of `Ends` counts all literals up to and
including that clause. Adjacent equal ends denote an empty clause.

```ada
with SAT; use SAT;
procedure Example_Client is
   Model : Assignment (1 .. 2);
   Result : Verdict;
begin
   --  (x or y) and (not x)
   Solve ([1, 2, -1], [2, 3], Result, Model);
   pragma Assert (Result = Satisfiable and then not Model (1) and then Model (2));
end Example_Client;
```

The length of Model declares the number of variables. Check `Valid`
for untrusted arrays. The limits on variables, clauses and literal
occurrences are each `2**24 - 1`. A formula with no clauses is true,
even with no variables. Any empty clause makes a formula false.

`SAT.Correct` requires that a SAT result satisfies every input clause
and that an UNSAT result has no model. The latter uses a constructive
existence test. The ghost procedure `Completeness` follows any satisfying
assignment through the exhaustive search to prove that the search must
succeed. The selected witness can differ from the supplied assignment.

`SAT.Solve` uses DPLL. It propagates a lone remaining literal, abandons
a branch on an empty residual clause, and explores both values of a free
variable when there is no unit. A separate mask records fixed variables.
The proof tracks a model selected by the exhaustive specification in ghost
code only. Failure restores the input state and rules out agreement with
that model on all fixed variables. The initial units preserve agreement
with the witness whenever one exists, so root failure rules out any model.
Each recursive call fixes one more variable, including calls after
backtracking.

`SAT.Reference.Solve` enumerates truth assignments. Use it on small inputs
only. Its worst-case time is exponential and stack use quadratic in the
number of variables. Proof assumes sufficient memory, including stack.

Run `make build test test-contracts flow prove format-check` here. Tests
compare with a separate truth table evaluator. Contracts execute the
exhaustive specification, so the contract test uses smaller cases.

See [DIMACS](DIMACS.md) for the proved parser and accepted grammar,
[the CLI](../../apps/sat_cli/README.md) for file input and
[the benchmark](bench/README.md) for optional AdaSAT comparisons.

## Propagation

The solver indexes every occurrence by signed literal in a flat table.
A single initial sweep finds root units and empty clauses. Each assignment
queues the range of clauses indexed by the newly false literal. Buckets
can contain extra clauses when variable numbers are sparse. Each clause
caches two positions. If both still hold true or unassigned literals,
there is no need to search for replacements.

The proof shows that each original clause is satisfied, has at least
two surviving occurrences, or is still pending. Once the queue drains,
the solver checks the learned clauses and can stop at the first branch
candidate. Repeated occurrences count separately. After backtracking,
the solver discards pending work only when it has restored a state
that was already fully propagated. It can safely reuse cached positions
because it rechecks both against the current assignment.

On this build the heap workspace uses about eight bytes per literal
occurrence, eight per clause and nine per variable including the mask.
Initial units propagate iteratively. After the first decision, search
uses a stack frame per assignment, including subsequent implications.
Very deep searches may require a larger stack.

## Conflict analysis

When a branch fails, search returns a falsified clause if one fits. As
the recursion unwinds, forced literals are resolved against their reasons.
A conflict independent of an assignment skips that level, even across
several decisions. At the decision it depends on, search learns the
asserting clause, tries the implied opposite value and resolves the two
conflicts if both fail. This uses decision-based learning, without a
first-UIP implication graph.

The solver caches 32 clauses in insertion order. An explanation wider
than 12 literals is discarded. Search can still backtrack chronologically
and prove both branches impossible. The width limit never truncates an
input clause. In particular, a missing explanation and a contradictory
input clause have different meanings.

The proof shows resolution preserves the selected witness when it exists.
This suffices to prove the verdict against the original formula. It does
not export a proof trace or require callers to trust a learned clause.

The branching heuristic prefers the first open clause in input order
and tries making the first free literal false to expose further units.
The solver restarts after 1,024 learned clauses, then after a further
4,096, retaining the cache. The final pass has no conflict budget and cannot request another
restart. An interrupted pass yields no verdict.

## Theory interface

`SAT.Modulo` takes a problem type, a size predicate and a predicate
`Admits` on total assignments. Its specification and completeness lemma
use the conjunction of Boolean and theory satisfaction. Plain SAT uses
a theory that accepts every assignment.

Instantiate its generic child `Engine` with a workspace and a `Probe`
procedure. Theory atoms occupy the first `Atom_Count` variables.
A full probe checks all atom values. With incremental checking enabled
the engine also probes the current partial assignment before each
Boolean decision. A rejecting probe marks conflicting atoms in `Core`.
If it mentions an unfixed variable, the engine explores both signs.
Otherwise it can explain the conflict with a clause, subject to the
same width limit as Boolean explanations.

Verify each instantiation with GNATprove. A full acceptance must
establish `Admits`. A rejection must preserve the specification witness
whenever one exists, as stated by `Valid_Answer`. The solver reuses the
workspace across backtracking and restarts. The theory must validate
any cached facts against the current assignment before using them.

## Checking an external answer

`SAT.Proofs.Accepted` checks a proposed verdict, model and certificate
against the original arrays. A true return establishes `SAT.Correct`.
Call `SAT.Proofs.Refuted` for UNSAT alone. See the [proof argument](ROADMAP.md)
and [external producer](../../libs/solver_io/README.md).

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

For clauses of length at least two, the solver indexes two watched
occurrences by signed literal.
After an assignment the solver tries the list for the newly false literal.
It moves watches to other non-false occurrences and immediately rechecks
a reported unit or conflicting clause. It retains up to 64 pending watch
lists so it can return to an assignment that forced several implications.
If the index gives no candidate, a full scan finds outstanding units
and conflicts before any decision.
The index can retain changes across backtracking. Proof establishes that
each reported candidate is unit or conflicting. Completeness of the index
is unnecessary for correctness and is not claimed. The index uses about
24 bytes per clause on the heap. The fixed mask uses a byte per variable.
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

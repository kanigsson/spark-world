# spark_sat

A SPARK solver for Boolean formulas in conjunctive normal form (CNF).
Use one-based arrays. Variable numbers start at one, a negative literal
means negation and each entry of `Ends` counts all literals up to and
including that clause. Adjacent equal ends denote an empty clause.

```ada
with SAT; use SAT;
with SAT.Reference;
procedure Example_Client is
   Model : Assignment (1 .. 2);
   Result : Verdict;
begin
   --  (x or y) and (not x)
   Reference.Solve ([1, 2, -1], [2, 3], Result, Model);
   pragma Assert (Result = Satisfiable and then not Model (1) and then Model (2));
end Example_Client;
```

The length of Model declares the number of variables. Check `Valid`
for untrusted arrays. The limits on variables, clauses and literal
occurrences are each 2**24 - 1. A formula with no clauses is true,
even with no variables. Any empty clause makes a formula false.

`SAT.Correct` requires that a SAT result satisfies every input clause
and that an UNSAT result has no model. The latter uses a constructive
existence test. The ghost procedure `Completeness` follows any satisfying
assignment through the exhaustive search to prove that the search must
succeed. The selected witness can differ from the supplied assignment.

`SAT.Reference.Solve` enumerates truth assignments. Use it on small inputs
only. Its worst-case time is exponential and stack use quadratic in the
number of variables. Proof assumes sufficient memory, including stack.

Run `make build test test-contracts flow prove format-check` here. Tests
compare with a separate truth table evaluator. Contracts execute the
exhaustive specification, so the contract test uses smaller cases.

See [DIMACS](DIMACS.md) for the proved parser and accepted grammar.

# spark_smt

SPARK theory solvers and Boolean encodings for [spark_sat](../../libs/spark_sat/README.md).

`SMT.Gates.Encode` defines a signed output literal by conjunction,
disjunction, exclusive or, or a conditional. Append the first `Count`
clauses to the Boolean problem, shifting their ends by the current
literal count. Use a fresh variable for each intermediate result and
assert the final result with a unit clause. `Equivalence` proves for
any assignment that satisfying the emitted clauses is equivalent to
giving the output the specified truth value.

Run `make build test test-contracts flow prove format-check`.

## Integer difference logic

`SMT.IDL.Atom` represents `X - Y <= Bound` with positive variable IDs
and a signed 32-bit bound. A false Boolean selects `Y - X <= -Bound - 1`.
Only rows selected by `Fixed` participate. `Negative_Cycle` checks a
nonempty sequence of atom IDs in which each selected right variable
is the next left variable, wrapping at the end, and the bounds sum
to a strictly negative number. `Refute` proves that such a certificate
excludes any assignment of mathematical integers.

`SMT.IDL.Theory.Check` solves selected rows by synchronous Bellman–Ford.
It returns a potential for every variable or a negative cycle and a
Boolean conflict mask. Follow `Edges (1 .. Used)` for the certificate.
The mask alone suffices for the contradiction. `Extend` starts from a
previous potential and works after adding or removing rows. There are
at most 2**20 variables. Step costs are bounded by the number of passes
times the largest possible magnitude, so all labels fit in 64 bits.
The proof assumes sufficient memory including stack for the work arrays.

## Equality with uninterpreted functions

`SMT.EUF.Check` takes a topologically ordered term DAG. Use the same
symbol number for all applications of a given function. Constants
are zero-argument applications. Each row tests equality of two terms.
True selects equality, false selects disequality. On success the class
labels form a model. Applications with equal argument classes have
the same result class. Interpret unobserved tuples arbitrarily in the
result sort. On failure the conflict mask selects asserted equalities
and a violated disequality. `Completeness` proves that no congruent
partition can satisfy these rows. The caller supplies well-sorted terms.

`SMT.EUF.Extend` reuses a certified congruence closure when more
atoms become fixed. It preserves every previous merge. If a branch
changes an old decision, start again with `Check`. A caller can ratify
an old result using the ghost predicate `Certified`.

## Boolean search

Use `SMT.IDL.Solver.Solve` or `SMT.EUF.Solver.Solve`. Number theory
atoms first. A Boolean assignment can have additional variables for
gates and purely propositional choices. Both solvers accept the same
one-based literal and cumulative clause-end arrays as SAT. The bounds
of the output arrays supply variable counts.

```ada
with SAT;
with SMT.IDL; use SMT.IDL;
with SMT.IDL.Solver;
procedure Example is
   Verdict : SAT.Verdict;
   Model : SAT.Assignment (1 .. 2);
   Values : Value_Array (1 .. 2);
begin
   --  X1 < X2 or X2 < X1
   Solver.Solve ([(1, 2, -1), (2, 1, -1)], [1, 2], [2],
                 Verdict, Model, Values);
end Example;
```

The [SMT-LIB client](../../apps/smt_cli/README.md) converts ground
formulas to this interface. Each call solves one logic. Mixed IDL and
EUF instances are outside this interface.

The Boolean solver checks partial assignments after unit propagation
and again on complete candidates. Set `Incremental => False` to defer
all checks to complete candidates. A conflict on a free atom causes a
split. A conflict on fixed atoms can be resolved with Boolean reasons.
Explanations wider than the SAT cache can hold still prune the branch.

A SAT result provides both the Boolean assignment and a theory model.
For UNSAT, each solver proves that the exhaustive specification has no
model. Its ghost `Completeness` lemma relates that specification to
arbitrary Boolean assignments paired with mathematical integer values
or a congruent partition. Only contract builds execute the exhaustive
specification at run time. Use small contract tests.

## Checking an external answer

Both solver packages expose `Validate`. Pass the original problem, a
claimed verdict and Boolean model, an extended CNF and an LRAT certificate.
Only use the result if `Accepted` is true. Its postcondition then gives
the same guarantee as `Solve`. For SAT the last two inputs can be empty.
The checker reconstructs the theory model from the Boolean assignment.

For UNSAT the extended CNF must begin with exactly the original clauses.
Additional clauses contain only theory literals. For each clause the checker
fixes its literals false and requires a theory conflict confined to those
atoms. Thus a solution of the original problem must satisfy the added
clauses too. The [SAT checker](../../libs/spark_sat/README.md) refutes the
extension and `SAT.Completeness` excludes that hypothetical solution.
The [producer](../../libs/solver_io/README.md) and its choice of cores
are outside the proof.

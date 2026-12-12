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

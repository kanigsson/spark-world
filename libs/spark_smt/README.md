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

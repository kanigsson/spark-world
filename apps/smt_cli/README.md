# spark-smt

Build with `make build` here. Run `bin/spark-smt [--lazy|--external] [FILE|-]` on a script or
send commands on standard input. This example asks for an integer between
two bounds, then checks a stronger condition in a temporary scope.

```sh
bin/spark-smt <<'SMT'
(set-logic QF_IDL)
(declare-const x Int)
(assert (< 2 x 4))
(check-sat)
(get-value (x))
(push 1)
(assert (distinct x 3))
(check-sat)
(pop 1)
(check-sat)
SMT
```

```text
sat
((x 3))
unsat
sat
```

By default the solver checks the theory on partial assignments before
branching and reuses previous theory work within a search. Pass `--lazy`
to check complete Boolean candidates only. Both modes learn from conflicts.

The program reads one command at a time, flushes replies and exits with
status zero on success. An input error stops the script with a diagnostic
on stderr and status one. Each `check-sat` starts a fresh search over the
active assertions. A new declaration, assertion, push or pop invalidates the
previous model.

## SMT-LIB subset

Select one logic with `set-logic`. Both logics support `Bool`, `true`, `false`,
`not`, `and`, `or`, `xor`, right-associative `=>`, `ite`, `=`, `distinct` and
simultaneous `let` bindings. Use `declare-const` or a nullary `declare-fun`
for constants. Names may be quoted with vertical bars.

- **QF_IDL** adds `Int`, decimal numerals, `+`, unary and binary `-`, and
  the comparisons `<`, `<=`, `>`, `>=`. For example, `(<= (- x y) (- 3))`
  requires x to be at least three less than y. Each arithmetic intermediate
  must reduce to a variable difference plus a constant, where either
  variable can stand for zero. Nonconstant integer conditionals introduce a
  fresh variable whose equalities to the two branches must also fit this
  fragment. Constants and intermediate arithmetic use checked signed
  64-bit integers. Each normalized difference bound must fit signed 32 bits.
- **QF_UF** adds nullary sorts such as `(declare-sort U 0)` and ground
  function applications such as `(declare-fun f (U Bool) U)` and
  `(declare-fun p (U) Bool)`. Equality respects congruence. For example,
  `(= a b)` implies `(= (p a) (p b))`. Boolean function arguments and
  results range over exactly two values.

Use `assert`, `push N`, `pop N`, `check-sat` and `exit`. Declarations are
scoped along with assertions. `set-info` metadata is ignored. The supported
`set-option` keys are `:produce-models` (default true) and `:print-success`
(default false). Quantifiers, mixed theories, parameterized sorts,
overloading and recursive definitions are outside the supported fragment.

After `sat`, `(get-value (x (f x true)))` evaluates ground expressions in
the current model. `(get-model)` prints definitions for declared constants
and functions. Uninterpreted values have names such as `(as @v3 U)`
local to the model. Functions use finite tables with a default result
for unseen argument tuples.

Use `--external` to [check an external certificate](../../libs/solver_io/README.md)
on each query. A rejected answer prints `unknown` and invalidates any
previous model. The default mode and `--lazy` use the built-in solvers.

## Verification

`make test` and `make test-contracts` exercise the protocol and model
queries. See the [benchmark instructions](bench/README.md) for differential
testing against exhaustive oracles, Z3 and cvc5, and for scheduling examples.

`make prove` and `make flow` delegate to [spark_smt](../../libs/spark_smt/README.md).
The library receives typed ground theory data and a propositional CNF.
The CLI handles syntax, name and sort resolution, arithmetic normalization,
composition of Boolean gates, variable numbering, model evaluation and I/O
outside that proof. Script sizes must fit the library limits and available
memory, including stack space for nested expressions and solver arrays.

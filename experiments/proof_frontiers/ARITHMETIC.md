# When does regrouping arithmetic change a proof?

For an unsigned decimal digit counter with a one-digit recursive model,
**write the two-digit update as `Q / 10 / 10`**. All five distributions
proved this version. Dividing by 100 left the same loop invariant open
on both word sizes. The difference disappeared in bases 2 and 16.

This extends the [Z3 digit-count experiment](CASES.md#a-proof-sensitive-division).
The [reference body](arithmetic/steps.adb) divides twice in `Places` and
multiplies by the squared radix in `Scale`. For each type and radix the
[generator](arithmetic.py) makes two independent edits. Each changes one
expression and keeps the [models, contracts](arithmetic/steps.ads) and
invariants fixed.

| Radix R | Reference | Change only division to `Q / (R * R)` | Change only multiplication to `Q * R * R` |
| ---: | ---: | ---: | ---: |
| 2 | 20/20 | 20/20 | 20/20 |
| 10 | 20/20 | 0/20 | 20/20 |
| 16 | 20/20 | 20/20 | 20/20 |

Each cell counts complete package proofs over two widths (Unsigned_32
and Unsigned_64), five distributions and two cold repetitions. We used
GNATprove FSF 15.0, FSF 16.1.0, FSF 16.2.0, Pro 27.1rc (20261210) and Pro 28.0w
(20261215) with Z3 and cvc5, 5,000 steps, a ten-second timeout and
counterexamples disabled. All 20 open proofs reached the step limit
on preservation of the `Places` invariant. All other checks proved.

The invariant counts digits already removed plus the length of the
remaining quotient. Two unfoldings of `Length` divide by the radix twice,
which matches the reference expression directly. This suggests a useful
way to choose the source expression when the invariant is hard to prove.
The experiment does not establish why individual solvers succeeded.

## Where the rewrites apply

For nonnegative Q and positive R, dividing twice with truncation gives
the same quotient as dividing by R². The product must be representable
in the divisor type. For example, if R is a variable of type
`Unsigned_8` holding 16, the product `R * R` in that type wraps to zero.
Then `Q / R / R` is defined and `Q / (R * R)` raises a division check.

`Scale` deliberately uses modular multiplication. Both groupings produce
the same residue modulo the word modulus. Checked signed arithmetic needs
a separate argument about intermediate overflow. For signed variables
holding `Integer'Last`, 2 and 0, multiplying the first two values first
can overflow, while multiplying the last two first gives a product of zero.

## Native results and replay

On an AMD Ryzen 9 3950X with GCC 16.2.1 (20261214), all 12 edited
functions had identical disassembly to their respective references at
`-O3 -march=native`. We found no machine-code cost to choosing the
easier decimal proof. Small timing differences between runs of identical
code are insufficient evidence of a speedup.

The [driver](tests_arithmetic/check_steps.adb) checks a one-digit loop
and successive multiplications at all supported scale counts. Inputs
include the ends of the word range and powers of the radix with their
neighbors. All 2,167,803 checks passed across 18 builds. The benchmark
makes a million calls per operation on words just below the maximum,
using `Pairs - 1` iterations for scaling. Five passes alternate build order.

Run `make -C experiments/proof_frontiers arithmetic` for cold proofs or
`make -C tools/research OPTIONS="--only arithmetic"` to [add a release](../../tools/research/README.md#adding-a-release).
The generated table pairs the proof outcomes, median package proof wall
and CPU seconds and median nanoseconds per call for each distribution. The run
directory retains the samples, disassembly and individual GNATprove reports.

# Which changes help a first-match search?

For this loop, **read the one-based window but state the invariant in the
caller's indices**. The slid window was faster than indexing the original
string on our workload. All five GNATprove installations proved the
caller-index invariant. Expressing the same fact in local coordinates
left the no-match postcondition open on every installation.

[Find](forms/windows.ads) searches 32 characters starting at `From`.
It returns the first matching index in the original string or zero.
The precondition guarantees a complete window. Each [generated edit](forms.py)
changes one choice in the [reference body](forms/windows.adb), keeping
the specification, search order and proof budget fixed.

| Edit | Full proofs | Checks per package | Same Find disassembly | Median ns/call |
| --- | ---: | ---: | --- | ---: |
| Reference | 15/15 | 18 | Yes | 9.34 |
| Inline the upper bound instead of naming `Last` | 15/15 | 17 | No | 9.12 |
| Return in two branches instead of an if expression | 15/15 | 18 | Yes | 9.90 |
| Give `Equal` an ordinary function body | 15/15 | 18 | No | 9.49 |
| Index `S` directly instead of sliding a slice | 15/15 | 16 | No | 24.82 |
| Replace universal inequality with negated existence | 15/15 | 18 | Yes | 9.53 |
| Quantify over local positions in the invariant | 0/15 | 18 | Yes | 9.31 |

Each row covers three fresh proofs on each of five installations. The
local version proved both initialization and preservation. The only
open check was the [postcondition for a zero result](forms/windows.ads#L12).
Z3 reached the step limit in all 15 attempts. The failing version is
included for diagnosis and excluded from successful proof timings.

## Why coordinates matter

After iteration `I` without a hit, the reference states

```ada
(for all J in From .. From + (I - 1) => S (J) /= Item)
```

The local version states

```ada
(for all J in 1 .. I => S (From + (J - 1)) /= Item)
```

The map `J ↦ From + (J - 1)` is a bijection between these ranges.
At the end of the scan, the first form matches the range in the public
postcondition. The second requires a change of variables. Negating an
existential over the original range still proved.

The same map explains why the slid window and direct access return
identical indices. For example, if `From = 41`, position 2 denotes index
42. A miss must remain zero. With `From = Positive'Last - 31` and
`J = 32`, evaluating `From + J - 1` from left to right can overflow.
The parenthesized expression stays within the window.

The other edits depend on the expressions being pure and defined on
the stated domain. The upper bound fits in Positive, the return selects
only the applicable branch, and both versions of the private helper
evaluate the same equality. A more complex function body may need a
contract to expose that equality to its callers.

## End-to-end verification time

Pro 28.0w completed the six successful proof commands in **36% less
wall time** than FSF 16.1 while using **5% more CPU time**. The separate
flow-only runs improved on both measures. These small invocations are
sensitive to startup costs and parallel execution. The measurements
compare complete distributions and cannot attribute a difference to
a single component.

| GNATprove | Proof wall s | Proof CPU s | Flow wall s | Flow CPU s |
| --- | ---: | ---: | ---: | ---: |
| FSF 15.0 | 8.935 | 8.264 | 3.676 | 3.389 |
| FSF 16.1.0 | 8.734 | 8.078 | 3.326 | 3.105 |
| FSF 16.2.0 | 8.671 | 8.051 | 3.323 | 3.100 |
| Pro 27.1rc (20261210) | 5.768 | 8.742 | 1.831 | 1.744 |
| Pro 28.0w (20261215) | 5.593 | 8.476 | 1.621 | 1.396 |

Each column gives the median of three totals on 2026-12-16 UTC. A proof total covers six
bodies and a flow total covers all seven. Flow runs are independent
`--mode=flow` commands. The two columns have different workloads.
For the reference alone, proof wall time ranged from 1.445 to 1.473 s
on FSF 16.1 and from 0.924 to 1.036 s on Pro 28.0w.
The [proof-pattern timings](../proof_patterns/README.md#time-to-prove-the-guided-examples)
show how the balance changes on a larger workload.

## Native code and replay

The [driver](tests_forms/check_windows.adb) passed 975 checks per body,
including absent, single and repeated matches, matches just outside the
window and strings ending at `Positive'Last`. Each of five timed passes
alternated the order of builds and made one million calls per body,
alternating misses and last-byte hits. The reference took 8.93–10.00
ns/call and direct indexing took 24.56–25.61 ns/call.

GCC 16.2.1 (20261214) at `-O3 -march=native` generated a 32-byte
comparison and vector test for the reference on an AMD Ryzen 9 3950X.
Direct indexing generated a scalar loop with bounds checks. For the
ordinary helper the disassembly changed only in the source line numbers
used by exception paths. Small timing differences between identical
instruction sequences should be treated as noise.

Run `make -C tools/research time OPTIONS="--only forms"` from the
repository root. The [runner](../../tools/research/README.md#comparing-end-to-end-time)
interleaves installations and reverses order on alternate repetitions.
Each invocation uses two jobs. Full proofs use Z3 at 5,000 steps with
a ten-second timeout and counterexamples disabled. See `timings.md` for
per-body wall and CPU times and ranges, and `results.json` for raw samples.

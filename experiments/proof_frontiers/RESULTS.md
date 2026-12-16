# Count replay, 2026-12-16

The 224-byte loop ran **5.75 times as fast** as the simple loop on a warm
1 MiB input. At 16 bytes the simple loop won.
The lowest tested Alt-Ergo budget that proved the blocked loop was
10,000 steps on FSF 15, 7,000 on both FSF 16 releases and 3,000 on both
Pro builds. All five proved both implementations at level 2.

## Runtime

Median ns per call across five alternating runs, with the observed range
in parentheses. The [replay](README.md) uses the original benchmark's best
of three batches, one match every eight bytes, a 64-byte-aligned buffer and
native optimization. AMD Ryzen 9 3950X, Linux x86-64, GCC 16.2.1,
`-O3 -march=native`. All three bodies passed 398,911 native checks each.

| Bytes | Simple | Block |
| ---: | ---: | ---: |
| 16 | 4.77 (4.70–4.81) | 6.46 (6.44–6.52) |
| 256 | 22.27 (21.75–22.37) | 10.34 (10.28–10.48) |
| 4,096 | 328.96 (316.77–329.20) | 60.33 (59.83–60.62) |
| 1,048,576 | 83,132.88 (80,449.82–83,671.97) | 14,462.91 (14,198.67–20,442.70) |

## Proof

Open checks for the complete extracted package. Both repetitions agreed.
The four numeric columns use Alt-Ergo alone. The simple loop proved in
every configuration except FSF 15 at 3,000 steps. FSF 15 reported
[unrecognized answers](SEARCH.md#proof-results) for the open checks in
those columns. The newer releases reported step limits. The open level-2
checks timed out.

| GNATprove | Body | 3,000 | 5,000 | 7,000 | 10,000 | Level 2 |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| FSF 15.0 | simple | 1 | 0 | 0 | 0 | 0 |
| FSF 15.0 | block | 6 | 4 | 3 | 0 | 0 |
| FSF 16.1.0 | block | 5 | 2 | 0 | 0 | 0 |
| FSF 16.2.0 | block | 5 | 2 | 0 | 0 | 0 |
| Pro 27.1rc (20261210) | block | 0 | 0 | 0 | 0 | 0 |
| Pro 28.0w (20261215) | block | 0 | 0 | 0 | 0 | 0 |
| FSF 15.0 | omit | 7 | 4 | 4 | 1 | 1 |
| FSF 16.1.0 | omit | 5 | 3 | 1 | 1 | 1 |
| FSF 16.2.0 | omit | 5 | 3 | 1 | 1 | 1 |
| Pro 27.1rc (20261210) | omit | 2 | 1 | 1 | 1 | 1 |
| Pro 28.0w (20261215) | omit | 2 | 1 | 1 | 1 | 1 |

The `omit` control removes `Natural (Part) <= J`. At 10,000 steps, every
installation left exactly the preservation of the remaining prefix-count
invariant in Tally open. With the bound, the prover can rule
out wrapping on the next addition to the 8-bit subtotal. Two extra checks
made the proof easier.

At 16 bytes, simple dominates block in runtime and amount of proof guidance.
For the three larger inputs, both are on the observed frontier when both
prove. At 3,000 steps only simple qualifies on FSF 16. Neither body
qualifies on FSF 15 at that budget.

## Scope

Run `make -C tools/research OPTIONS="--only replay"` from the repository
root with the five installations configured in the [shared runner](../../tools/research/README.md).
Use `make replay REPS=2 WORKERS=6` in this directory for a [cold run](README.md).
Native timings precede proof. Concurrent
proof runs are suitable for comparing outcomes here. Use sequential runs to
study timing. The minimum passing budget may lie between sample points.

| GNATprove | Bundled GCC runtime | Why3 | Alt-Ergo |
| --- | --- | --- | --- |
| FSF 15.0 | 15.1.0 | 1.7.1+git | 2.6.0 |
| FSF 16.1.0 | 16.1.0 | 1.8.2+git | 2.6.1 |
| FSF 16.2.0 | 16.1.0 | 1.8.2+git | 2.6.5 |
| Pro 27.1rc | 15.3.1 | 1.8.2+git | 2.6.1 |
| Pro 28.0w | 16.2.1 | 1.9.0 | 2.6.1 |

The 16.2.0 distribution's bundled GCC itself reports 16.1.0 and has a
matching runtime tree. The experiment invoked each installation directly
and checked it independently. The normal repository pin remains unchanged.
The Pro builds generated 64 checks for block and the FSF builds generated
61. These data compare complete toolchains. They do not identify which
component explains the difference.

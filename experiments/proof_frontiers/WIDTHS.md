# Where does a smaller block help?

For the warm, aligned strings in this experiment, a 128-byte block first
paid off at 128 bytes. At 224 bytes the wider block won, but at 256 bytes
the smaller one won again. The narrower loop processes exactly two blocks
at 256 bytes. The wider one has a 32-byte tail. At 1 MiB the wider loop
was about 1.39 times as fast as the narrower one.

## Measurements

Run `make widths WORKERS=6 REPS=2` with the five installations from the
[Count replay](RESULTS.md). These results are from 2026-12-16 on the same
machine and compiler. Each entry is median ns per call across five runs
in alternating order. Each run uses the best of three batches. Every
eighth byte matches. Only the library's scalar build disables GCC tree
vectorization. All six builds passed 398,911 checks each.

| Bytes | Native simple | Native 128 | Native 224 | Scalar simple | Scalar 128 | Scalar 224 |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 16 | 4.75 | 6.44 | 6.46 | 9.13 | 10.46 | 10.57 |
| 127 | 15.37 | 18.96 | 18.97 | 66.33 | 69.50 | 69.63 |
| 128 | 12.15 | 7.00 | 13.71 | 66.86 | 60.23 | 71.22 |
| 129 | 12.22 | 8.35 | 14.86 | 67.23 | 62.57 | 71.30 |
| 223 | 21.90 | 19.21 | 26.12 | 113.80 | 106.43 | 115.16 |
| 224 | 19.83 | 13.99 | 7.25 | 113.90 | 107.58 | 97.33 |
| 225 | 19.97 | 15.12 | 9.03 | 114.31 | 105.29 | 95.86 |
| 256 | 22.22 | 9.25 | 10.37 | 128.54 | 118.65 | 108.38 |
| 4,096 | 326.41 | 80.48 | 60.20 | 1,867.66 | 1,747.58 | 1,638.13 |
| 1,048,576 | 82,931.06 | 19,742.97 | 14,173.52 | 478,240.03 | 443,252.88 | 420,705.64 |

GCC reported 32-byte vectors for the simple loop and for both the full
blocks and the tail in each blocked loop. In the disassembly the simple
loop widens comparison results with `vpmovzxbw` and `vpmovzxwd`. The two
block loops use four or seven `vpcmpeqb` instructions per full block and
reduce byte lanes before widening. The scalar controls lack these vector
operations. Both the choice of reduction and the length of the tail matter.

## Native frontiers

The 128-byte body has exactly the same proof guidance as the 224-byte
body. Each uses five loop invariants, a loop variant and a helper contract.
The simple loop uses one invariant. In this first run the two widths gave
the same proof outcomes at every setting. Both proved at level 2 on all
five installations. With Alt-Ergo alone, both proved at all four budgets
on 27.1rc and 28.0w, at 7,000 and 10,000 steps on FSF 16.1 and 16.2,
and at 10,000 steps on FSF 15. Only the simple loop qualified at lower
budgets, except at 3,000 steps on FSF 15 where no body qualified.
The [Count replay](RESULTS.md#proof) explains the FSF 15 diagnostics.

When all three qualify, the frontier by invariant count and median time is
as follows.

| Tested sizes in bytes | Implementations on the frontier |
| --- | --- |
| 16, 127 | simple |
| 128, 129, 223, 256 | simple and 128 |
| 224, 225, 4,096, 1,048,576 | simple and 224 |

These are individual samples. A useful next test would sweep the remainders
for both block widths, vary alignment and match density, and check whether
a change in tail handling would justify any additional proof guidance.

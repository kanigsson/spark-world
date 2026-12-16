# Three comparisons under common contracts

The two bodies implement the same [SPARK specification](cases/kernels.ads).
This isolates one operation from each research area. The measurements
apply to these examples. The original libraries have broader APIs and
their own end-to-end proof requirements.

| Operation | [Baseline](cases/baseline/kernels.adb) | [Alternative](cases/alternative/kernels.adb) | Median ns/call | Guidance count |
| --- | --- | --- | ---: | ---: |
| Levenshtein distance | One row with saved diagonal | Two rows with a copy | 53,368 → 55,238 | 5 → 3 |
| Longest common prefix of suffixes | One byte at a time | Two bytes with a tail | 3,907 → 3,657 | 1 → 3 |
| Decimal digit count | One digit at a time | Two digits at a time | 13.26 → 4.06 | 1 → 1 |

Guidance counts loop invariants, loop variants and assertions in the body.
The common specification and ghost models are excluded. Both bodies proved
on every installation. Both distance and prefix implementations make the
frontier by median time and guidance. For digit count, the two-digit loop
is about 3.3 times as fast with the same number of invariants.

- **Distance** specializes [Sequence_Diffs.Distances](../sequence_diff/src/sequence_diffs-distances.ads)
  to one-based strings of up to 4,096 bytes and unit substitutions. Both
  return the exact grid optimum. A separate previous row preserves the
  old cells and removes two invariants at the cost of a second buffer
  and a row copy. The workload uses two 128-byte strings with 32
  substitutions. The timing ranges overlap slightly.
- **LCP** isolates the common-prefix operation from [suffix sorting](../../libs/spark-sais/src/induced/bwt_induced-suffixes.ads).
  Both results cover equal bytes until the first mismatch or the end of
  the shorter suffix. The pairwise loop needs a bound and a termination
  variant in addition to the equality invariant. The workload compares
  the first two suffixes of 4,096 identical bytes. Short matches and
  document boundaries require separate experiments.
- **Places** uses the [Word_Length recurrence](../float_text/src/float_text-strings.ads#L152)
  from decimal formatting on the full unsigned 64-bit range. This measures
  digit counting alone. The workload uses the million values immediately
  below the largest word, all with 20 digits.

## A proof-sensitive division

Writing the two-digit update as `Q / 10 / 10` follows two steps of the
recursive model. Replacing it with `Q / 100` left invariant preservation
open at 5,000 Z3 steps on all five installations in a focused trial.
GCC generated identical disassembly for `kernels__places` in both cases.
This is a source-level change that helped the prover at no observed
machine-code cost on this compiler.

To repeat this diagnostic from the project directory, run the following
with the chosen installation on PATH. The last command is expected to
report an open check on the builds below. The focused trial is excluded
from the frontier.

```sh
scratch=$(mktemp -d)
cp -R cases cases.gpr "$scratch/"
(
  cd "$scratch" || exit 1
  sed -i 's|Q := Q / 10 / 10;|Q := Q / 100;|' cases/alternative/kernels.adb
  env -u GNATPROVE_CACHE gnatprove -Pcases.gpr -XBODY=alternative -j2 \
    --limit-subp=kernels.adb:54 --prover=z3 --steps=5000 --timeout=10 \
    --counterexamples=off --checks-as-errors=on
)
```

## Replay

Use the [Count setup](README.md#replay) and run `make cases WORKERS=6`.
The [runner](cases.py) freezes both bodies and the specification from the
working tree. It tests them against a full edit matrix, slice comparisons
and decimal images, then times five runs in alternating order. The
[tests](tests/check_kernels.adb) and [benchmark](tests/bench_kernels.adb)
are ordinary Ada, outside the proof. The benchmark checks accumulated
results. Each body passed 5,214 tests.

The 2026-12-16 replay used the [same hardware and compiler](SEARCH.md#replay)
as Count. GNATprove FSF 15.0, 16.1.0 and 16.2.0 each proved 116 baseline
and 124 alternative checks. Pro 27.1rc (20261210) and 28.0w (20261215) proved
118 and 126. Each body ran twice per installation with fresh directories,
caching disabled, Z3 at 5,000 steps, a ten-second timeout and counterexamples
disabled. The runner requires complete package proofs including ghost models,
termination, postconditions and the expected guidance. See `results.json`
in the printed directory for the individual samples and tool hashes.

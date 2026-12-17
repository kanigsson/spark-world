# Fast_Strings performance and proof effort

[Open the interactive plot](guidance.html) locally. Choose an operation,
workload and release. The table below the plot applies the same proof
budget to every release. Try Count on 1 MiB, then 16 bytes. Check the
5,000-step box to see when the choice changes across releases.

## What changed across releases?

All five installations proved the same **seven out of 56** candidate
proofs at 10,000 Alt-Ergo steps. Across the six implementations, the
only successful deletion was `Done <= S'Length` in blocked Count. That
reduction also passed a full Fast_Strings proof at level 2 on each
installation. Removing the similar-looking bound on `Part` left the
prefix equality in Tally unproved. Removing the range invariant in
blocked Find left a range check open.

| Implementation | Invariants before → smallest confirmed | Guidance lines | 5,000-step probe |
|---|---:|---:|---|
| Count, scalar | 1 → 1 | 3 | All pass |
| Count, blocks of 224 | 5 → 4 | 19 → 18 | Both proofs pass on Pro, hit the step limit on FSF 16 and give an unknown answer on FSF 15 |
| Find, scalar | 1 → 1 | 1 | All pass |
| Find, blocks of 256 | 4 → 4 | 10 | All pass |
| May_Match, direct indexing | 1 → 1 | 4 | All pass |
| May_Match, sliding slices | 1 → 1 | 17 | All pass |

The screen covered every subset of the existing loop invariants within
each implementation. Of 280 trials, 35 passed, 132 reached a step limit,
84 timed out and 29 had unknown answers. A timeout or an unknown answer
leaves open whether a smaller proof could succeed. The lower-budget
probe covers the seven finalists once each per release. These comparisons
combine changes in GNATprove, its runtime and bundled provers.

## Measurements

On the 1 MiB Count workload, the choice **reverses** when switching
from a three-second wall budget to a four-second CPU budget. These are
illustrative thresholds applied to the recorded medians. The blocked
implementation is about four times faster on that input.

| GNATprove | Block without Done, wall s | CPU s | Fastest within 3 wall s | Fastest within 4 CPU s |
|---|---:|---:|---|---|
| FSF 15.0 | 6.682 | 3.869 | Scalar | Block |
| FSF 16.1.0 | 4.008 | 3.744 | Scalar | Block |
| FSF 16.2.0 | 3.996 | 3.755 | Scalar | Block |
| Pro 27.1rc (20261210) | 2.847 | 6.870 | Block | Scalar |
| Pro 28.0w (20261215) | 2.704 | 6.636 | Block | Scalar |

All 105 fresh serial confirmations passed, three per release and
finalist. Removing Done slightly lowered median wall and CPU times on
all five builds. The small differences need more repetitions to assess.
The reversal above also holds with the original five invariants.

| Operation and input | Scalar or direct, ns/call | Block or sliding, ns/call |
|---|---:|---:|
| Count, 1 MiB | 91,132 | 22,835 |
| Count, 16 bytes | 4.98 | 6.28 |
| Find, 4 KiB miss | 117.04 | 52.39 |
| Find, 4 KiB first byte | 4.95 | 3.41 |
| May_Match, no candidate | 178.19 | 7.89 |
| May_Match, first candidate | 4.15 | 7.63 |

The biggest workload effect is in May_Match. The sliding filter is
about 23 times faster when rejecting a window, but direct indexing
wins when the very first start is a candidate. With a single invariant
each, counting invariants misses the extra guidance in Possible.

Native medians use five samples on warm data, GCC 16.2.1 with
`-O3 -march=native` on a Ryzen 9 3950X. Count matches every eighth byte.
All seven builds passed 398,911 library checks each. The initial search,
lower-budget probes and library proofs overlapped on this host. Their
times are excluded. Benchmarking and serial confirmations started after
all three batches finished.

## What the plot measures

- **Frozen originals** compares the two implementations of one operation
  with their original proof guidance. **Fewest per body** selects the
  smallest confirmed invariant sets for each implementation on the chosen
  release. **All finalists** also shows the cost of a redundant annotation.
  This optimization searches a fixed set of bodies and deletions.
- A point is on the frontier if no other qualifying point is at least as
  good on both axes and strictly better on one. The chart uses medians,
  with bars from minimum to maximum. Overlapping ranges warrant caution.
  The slider filters observed costs. The optional 5,000-step filter
  requires an additional successful run, keeping the timed budget fixed.
- Wall and CPU time cover one cold GNATprove invocation on an extracted
  operation with its helpers and ghost model, from startup through
  reporting. CPU time includes child processes. Each run uses two jobs,
  Alt-Ergo alone, a five-second solver timeout and no counterexamples.
  A proof must pass the screen and every confirmation. Each proposed
  reduction must also pass a separate full library proof at level 2
  with four jobs. Only the isolated confirmations are timed for the plot.
- Invariant counts include nested helpers. Guidance lines count physical
  lines of loop invariants, loop variants and helper pre/postconditions
  in these frozen sources. Shared operation contracts and ghost models
  are excluded. These are proxies for maintenance burden. The experiment
  does not measure how long it took someone to discover the proof.

## Reproduce

From the repository root, [configure the installations](../../tools/research/README.md#adding-a-release)
and run the following on a quiet machine.

```sh
make -C tools/research REPS=3 OPTIONS="--only guidance --fresh"
```

The [runner](guidance.py) uses parallel discovery, then benchmarks and
confirms proofs serially, rotating releases and reversing order on
alternate passes. Omit `--fresh` for incremental exploration. Timings
from reused proofs are descriptive only. Open the run's
`guidance/guidance.html` locally. Its `results.md` includes all subset
outcomes, `timings.md` gives individual ranges and `results.json` keeps
the commands, inputs, samples and failed checks. A suffix in a variant
name lists the omitted invariants.

The library and tests come from `dcbe2de`. Scalar Count and byte Find
come from `0d8e5a7`. The new direct May_Match exits on the first triple
of matching bytes. It shares the sliding implementation's contract.
A negative answer excludes all matches in 128 possible starts. A positive
answer still requires a full comparison. Both implementations examine
the same first, middle and last bytes. The [driver](bench_guidance.adb)
tests every start, true matches and false positives, including a window
ending at `Positive'Last`. It exposes the private filter through a
native-only wrapper. That workload measures one filter call.

The isolated packages retain the public contracts or private filter
contract, and the recursive Prefix_Count or ghost Matches where needed.
The harness checks analyzed entities, termination, postconditions and
invariant initialization and preservation against an independent
inventory. It rejects skipped analysis, assumptions and justified checks.
Only loop invariant pragmas vary within an implementation. The full
build preserves blank lines at deletion sites to keep source locations
in generated exception paths stable. It checks identical disassembly
before sharing native samples. These experiments leave the shipped
library unchanged.

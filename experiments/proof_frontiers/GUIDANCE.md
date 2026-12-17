# Fast_Strings performance and proof effort

[Open the interactive plot](guidance.html) locally. Choose an operation,
workload and release. The table below the plot applies the same proof
budget to every release. Try Count on 1 MiB, then 16 bytes. Check the
5,000-step box to see when the choice changes across releases.

The plot combines three batches on the same host with identical tool
identities. The [scan study](#reverse_find-and-ascii_prefix) adds two
operations and seven proof rewrites. The [text study](#is_utf8-and-substring-search)
measures how these helpers affect the cost of proving their callers.
Compare variants within one operation. Prover step counts have different
meanings across solvers.

## Count, Find and May_Match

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

### Measurements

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

## Reverse_Find and ASCII_Prefix

The [scan experiment](scans.py) compares two scalar loops with the
library's 256-byte scans. It uses byte Reverse_Find from `0d8e5a7` and
derives a scalar ASCII_Prefix from the library's final byte loop.
The private ASCII_Prefix returns a length, including zero on empty
strings. A native-only wrapper measures this function directly.

**No invariant deletion passed** for either scan at 10,000 steps. We
screened all 36 subsets, including originals, plus seven separate
rewrites of the fully annotated block scans. Both scans try three edits.

| Suffix | Edit |
|---|---|
| `+exists` | Express the skipped region as the absence of a counterexample. |
| `+bounds` | Use an explicit suffix for Reverse_Find and a guarded whole-range quantifier for ASCII_Prefix. Guard `Stop + 1` with `Stop < S'Last` to avoid overflow. |
| `+assert` | After rejecting a block, assert the property of the enlarged region before moving the boundary. |

The seventh edit, `ascii-block+bit`, replaces `Bits < 128` in ASCII_Chunk's
invariant with `(Bits and 16#80#) = 0`. All edits preserve the operation
and helper contracts. Within each implementation the full library
disassembly matched across all tested finalists.

### One more assertion can help at a tight limit

For Reverse_Find the additional assertion covers both the current block
and the previously excluded suffix.

```ada
exit when Contains (S (Stop - (Scan_Size - 1) .. Stop), Item);
pragma Assert
  (for all J in Stop - (Scan_Size - 1) .. S'Last => S (J) /= Item);
Stop := Stop - Scan_Size;
```

At 5,000 Alt-Ergo steps every reverse variant passed. After inspecting
the reported steps, we tried **500 steps** twice per release and variant.
The original blocked loop left its postcondition open on every release.
Only FSF 16.1 and 16.2 proved the assertion variant both times. Both Pro
builds reported step exhaustion and FSF 15 returned unknown. The scalar
loop passed everywhere. Select Reverse_Find and require both 500-step
passes to see how the choice changes. This is an exploratory threshold
chosen from these runs. It does not establish a general regression.

### The ASCII helper changes the solver choice

At 10,000 Alt-Ergo steps the original blocked ASCII scan left the
initialization and preservation of ASCII_Chunk's bitwise invariant
open on all five installations. The caller's postcondition alone would
have hidden this. Even the high-bit rewrite failed to close the proof.
We repeated the entire ASCII search with Z3. The plot uses Z3 for
**both** ASCII implementations and retains separate Alt-Ergo outcomes.
The additional Alt-Ergo filter requires the 10,000-step probe to pass.
It leaves only the scalar implementation in this batch.

### Scan measurements

All 165 fresh serial confirmations passed at 10,000 steps. The table
shows median wall / CPU seconds for the complete isolated proofs. Each
cell summarizes three runs with two GNATprove jobs.

| GNATprove | Reverse scalar | Reverse block | Reverse block + assert | ASCII scalar | ASCII block |
|---|---:|---:|---:|---:|---:|
| FSF 15.0 | 1.37 / 1.17 | 1.97 / 1.92 | 2.03 / 1.98 | 1.38 / 1.25 | 1.74 / 2.10 |
| FSF 16.1.0 | 1.34 / 1.14 | 1.92 / 1.95 | 2.00 / 1.99 | 1.31 / 1.20 | 1.72 / 2.09 |
| FSF 16.2.0 | 1.31 / 1.13 | 1.91 / 1.94 | 1.99 / 1.98 | 1.33 / 1.22 | 1.73 / 2.10 |
| Pro 27.1rc | 0.82 / 1.09 | 1.38 / 2.78 | 1.45 / 2.92 | 0.82 / 1.15 | 1.17 / 2.53 |
| Pro 28.0w | 0.80 / 1.04 | 1.36 / 2.72 | 1.42 / 2.88 | 0.80 / 1.13 | 1.16 / 2.54 |

The added assertion helped at 500 steps on FSF 16, yet slightly raised
median proof time at 10,000 steps on both FSF 16 installations. On
both Pro builds the original blocked loop came in under 1.5 wall
seconds. No FSF build did. The reverse scan uses one invariant in the
scalar loop and four in the blocked body, as does the ASCII scan.

| 4 KiB workload | Scalar ns/call | Block ns/call |
|---|---:|---:|
| Reverse_Find, absent | 118.14 | 64.62 |
| Reverse_Find, hit at the last index | 5.31 | 2.34 |
| ASCII_Prefix, all ASCII | 107.59 | 63.50 |
| ASCII_Prefix, first byte non-ASCII | 5.58 | 7.53 |
| ASCII_Prefix, last byte non-ASCII | 80.01 | 43.72 |

Blocking wins both reverse workloads. For ASCII_Prefix the scalar loop
wins on an immediate stop. These are five-sample medians on warm
buffers under the same native compiler as the first batch. The plot
shows the ranges, which are wide for some of the longer scans.

The scan study also includes 325 screens, 85 lower-budget probes and
50 exploratory trials. Discovery batches overlapped. Their timings
are excluded from the comparisons.
The driver checks empty inputs, every match position at lengths around
256 and 512, repeated matches, bytes 127 and 128 and slices ending at
`Positive'Last`. Each of the 11 builds passed 398,911 library checks.

## Is_UTF8 and substring search

The [text experiment](text_cases.py) compares the frozen library with
two new scalar alternatives. The [driver](bench_text.adb) uses 4 KiB
inputs. The plot charges each body for all its dependencies, even if
those helpers were measured separately in an earlier study.

- **Is_UTF8** checks completeness and the same valid-byte predicate in
  both bodies. The scalar loop tests each byte until one fails. The
  library skips an ASCII prefix and checks blocks of up to 256 bytes,
  carrying three preceding bytes across each boundary. Both use Z3.
- **Substring search** measures Find and Reverse_Find separately at
  runtime. The proof cost covers both directions together because the
  library shares a single Search loop. It switches from a byte search to
  a different anchor after a mismatch and can filter 128 candidate starts
  at a time with May_Match. The scalar loops compare slices at each legal
  start. Both use Alt-Ergo. An empty pattern returns zero and overlapping
  matches count.

We screened all 46 subsets of the new loops' invariants, including the
four original sets. The blocked implementations retain four invariants
in the ASCII helpers and eight in the byte searches and filter. Those
helpers are proved on every run. The harness checks entity IDs separately
so a successful byte overload cannot stand in for the substring overload.

Each blocked body also has one `+bounds` rewrite with all invariants
present. Is_UTF8 quantifies over `S'First .. S'First - 1 + Done` instead
of guarding a quantifier over the whole string. Subtracting one before
adding Done avoids forming a one-past-the-end index. Search replaces
`J not in Lo .. Hi` with `J < Lo or J > Hi` in **both** loops.

All five installations selected the same seven of 48 candidates at
10,000 steps. Of 240 trials, 35 passed, 39 exhausted their step budget
and 166 timed out. Discovery and library checks ran concurrently.
Their times are excluded from the plot.

| Implementation | Invariants before → smallest confirmed | Guidance lines |
|---|---:|---:|
| Is_UTF8, scalar | 1 → 1 | 2 |
| Is_UTF8, blocked | 7 → 6 | 34 → 33 |
| Both substring searches, scalar | 2 → 2 | 6 |
| Both substring searches, blocked | 13 → 13 | 86 |

### A second removable bound

All five installations proved the blocked Is_UTF8 without
`Done <= S'Length`. Its loop guard already requires `Done < S'Length`
at the invariant. The remaining invariant describes every byte before
Done. Removing that fact on its own left the Is_UTF8 postcondition open
on every installation. Removing the local prefix invariant in Valid_Block
instead left that helper's postcondition open.

The reduction also passed all five level 2 library proofs, covering
367 checks on each FSF build and 371 on each Pro build. Like Count,
this saving was already available on FSF 15.

### A change in the search window matters at 5,000 steps

No substring deletion passed at 10,000 steps. Of 170 deletion trials,
160 timed out, so a smaller proof remains possible. Deleting just the
invariant excluding matches outside the inner window left two checks
open everywhere, preservation of the outer exclusion invariant and the
no-match postcondition.

FSF 16.1 and 16.2 proved the original blocked search at 5,000 steps.
With the rewrite both ran out of steps proving the same part of the
Search postcondition. When the result is zero, **no start in the string
matches**. Both Pro releases exhausted the budget on this obligation
with either spelling. FSF 15 returned unknown on both. All scalar
searches passed, as did every UTF-8 finalist. To see the effect, select
Substring search, choose a miss and require the 5,000-step pass. This
is a single probe per combination.

### Text measurements

For a forward miss, try **Frozen originals** in the plot with the
5,000-step filter off. Set a budget of **10 wall seconds**, then switch
to CPU seconds and reset the slider to **10**. Only the Pro builds fit
the blocked search into the wall budget. Only the FSF builds fit it
into the CPU budget. All three repetitions on each build agree with
that split. The scalar proof fits both budgets everywhere.

All 105 fresh serial confirmations passed. Each cell gives median
wall / CPU seconds for three runs at 10,000 steps. Removing the UTF-8
range invariant slightly reduced median CPU time everywhere, with no
consistent wall-time improvement.

| GNATprove | UTF-8 scalar | UTF-8 block | UTF-8 block − range | Search scalar | Search block |
|---|---:|---:|---:|---:|---:|
| FSF 15.0 | 2.09 / 2.61 | 3.90 / 5.39 | 4.00 / 5.34 | 2.79 / 2.66 | 10.61 / 9.05 |
| FSF 16.1.0 | 2.11 / 2.71 | 4.01 / 5.68 | 4.01 / 5.64 | 2.76 / 2.74 | 10.58 / 9.47 |
| FSF 16.2.0 | 2.09 / 2.68 | 4.07 / 5.69 | 4.09 / 5.62 | 2.72 / 2.74 | 10.50 / 9.42 |
| Pro 27.1rc | 1.41 / 2.34 | 3.09 / 7.39 | 3.13 / 7.28 | 2.15 / 4.80 | 9.38 / 21.64 |
| Pro 28.0w | 1.41 / 2.39 | 3.07 / 7.54 | 3.07 / 7.46 | 2.14 / 4.76 | 9.23 / 21.69 |

The choice also depends on where the scan stops. The blocked substring
search was **124 times faster** on a forward miss. On a first-position
hit, the scalar body was faster and cheaper to prove on every release.
The scalar validator also won on an invalid first byte.

| 4 KiB workload | Scalar ns/call | Block ns/call |
|---|---:|---:|
| Is_UTF8, ASCII only | 17,391.77 | 79.01 |
| Is_UTF8, valid four-byte sequences | 17,157.18 | 911.50 |
| Is_UTF8, invalid first byte | 7.39 | 17.36 |
| Is_UTF8, invalid continuation near end | 17,150.81 | 630.64 |
| Find, miss | 15,728.85 | 126.58 |
| Reverse_Find, miss | 15,505.79 | 144.78 |
| Find, first start | 8.48 | 13.71 |
| Reverse_Find, last start | 8.41 | 12.21 |
| Find, filtered late hit | 15,502.30 | 566.99 |
| Reverse_Find, filtered late hit | 15,509.83 | 520.38 |

Misses look for `aaaaab` in repeated `a` bytes. The filtered workload
places a single `there ` at the far end of repeated `the three trees `
in the search direction. Each value is the median of five warm samples.
All seven builds passed 398,911 library checks each. Disassembly matched
across proof variants of the same body.

## What the plot measures

- **Frozen originals** compares the two implementations of one operation
  with their original proof guidance. **Fewest per body** selects the
  smallest confirmed invariant sets for each implementation on the chosen
  release, breaking ties by guidance lines. **All finalists** also shows
  redundant annotations and rewrites. This search covers a fixed set
  of bodies, deletions and equivalent formulations.
- A point is on the frontier if no other qualifying point is at least as
  good on both axes and strictly better on one. The chart uses medians,
  with bars from minimum to maximum. Overlapping ranges warrant caution.
  The slider filters observed costs. The optional 5,000-step filter
  requires an additional successful run, keeping the timed budget fixed.
- Wall and CPU time cover one cold GNATprove invocation on an extracted
  operation with its helpers and ghost model, from startup through
  reporting. CPU time includes child processes. Each run uses two jobs,
  a five-second solver timeout and no counterexamples. The solver is
  Z3 for ASCII_Prefix and Is_UTF8, and Alt-Ergo for the other operations.
  A proof must pass the screen and every confirmation. Each proposed
  reduction must also pass a separate full library proof at level 2
  with four jobs. Only the isolated confirmations are timed for the plot.
- Invariant counts include nested helpers. Guidance lines count physical
  lines of invariants, loop variants, assertions and helper contracts
  in these frozen sources. Shared operation contracts and ghost models
  are excluded. These are proxies for maintenance burden. The experiment
  does not measure how long it took someone to discover the proof.

## Reproduce

From the repository root, [configure the installations](../../tools/research/README.md#adding-a-release)
and run the following on a quiet machine.

```sh
make -C tools/research REPS=3 OPTIONS="--only guidance --fresh"
```

To run a smaller experiment, replace `--only guidance` with `--only scans`
or `--only utf8-search`. Open `scans/guidance.html` or
`utf8-search/guidance.html` respectively.

The [runner](guidance.py) uses parallel discovery, then benchmarks and
confirms proofs serially, rotating releases and reversing order on
alternate passes. Omit `--fresh` for incremental exploration. Timings
from reused proofs are descriptive only. Open the run's
`guidance/guidance.html` locally. Its `results.md` includes all subset
outcomes, `timings.md` gives individual ranges and `results.json` keeps
the commands, inputs, samples and failed checks. A minus suffix lists omitted
invariants. A plus introduces one rewrite.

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
Only the designated proof pragmas vary within an implementation. The full
build preserves blank lines at deletion sites to keep source locations
in generated exception paths stable. It checks identical disassembly
before sharing native samples. These experiments leave the shipped
library unchanged.

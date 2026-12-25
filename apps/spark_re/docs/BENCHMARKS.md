# Simulator measurements

## Comparing the three Ada engines

Run `make bench` in `apps/spark_re` for a local comparison. The
[driver](../tests/bench_regex.adb) reads the current kernel sources once
and checks that every engine gives the same result on every record.
[Regex_Workloads](../tests/regex_workloads.adb) defines the patterns,
including the equivalent whole-record expressions for `GNAT.Regexp`.
The two Regpat timing controls for `^a{1,2}?b$` and `^a*?a$` use greedy
repetition. A wrong answer would invalidate a speed comparison. The
correctness tests exercise the lazy forms directly in spark_re.

The timing columns are median microseconds per batch of `records` or
per compilation. Each trial doubles its iteration count until it lasts
at least 10 ms and then measures five samples. A search has a precompiled
pattern and includes scanning and counting all hits. `reuse` initializes
one workspace before timing. `once` calls `Search` for each record.
`build-sized` includes `Capacity_For` and compilation, `known` compiles
into a pre-sized object, and `default` reuses an object with the full
budget. The Regexp compilation trial includes finalization.

The last four columns measure the objects themselves in bytes. `code`
is a sized SPARK program, `work` a separate reusable matcher, `pat` a
Regpat pattern, and `dfa-handle` only the Regexp handle. The handle
points to additional heap storage. None of these four columns measures
temporary stack use.

To reproduce the source workload below after changing `src/`, first
build the driver, then run it on the frozen input. These commands
assume the working directory is `apps/spark_re`.

```sh
gprbuild -P tools.gpr -j4 bench_regex.adb
input=$(mktemp)
rev=47dfb07d4008984c734c0d32bbc82571d6c2f20e
git -C ../.. ls-tree -r --name-only "$rev" apps/spark_re/src |
  while read -r file; do git -C ../.. show "$rev:$file"; done > "$input"
sha256sum "$input"
bin/bench_regex "$input"
```

This gives 10,629 records totalling 373,427 bytes excluding LF.
The SHA-256 of the file with delimiters is
`c553874b3939d58752c1fd1bf5751bf15314b8f5298ef482316fc6a80017c5f8`.

## Frozen comparison on 25 December 2026

GNAT Pro 28.0w (20261213-162), Ada 2022, `-O2` and runtime checks,
Linux x86-64 on a Ryzen 9 3950X. Seven launches per version on CPU 12,
alternating the order. Concurrent proof jobs excluded CPUs 12 and 28,
which share a physical core. All engines agreed on every timed record.

These are milliseconds for one pass per source expression, adding
per-expression medians. The 20 passes cover 212,580 record searches.
The second row removes `.*(Alphabet|Pattern)`, which took 403 ms on
Regpat. The baseline used the same driver inputs and a reusable matcher.

| Source searches | Baseline `47dfb07d` | Reusable | One-shot | GNAT.Regpat | GNAT.Regexp |
| --- | ---: | ---: | ---: | ---: | ---: |
| All 20 | 134.00 | 12.65 | 12.70 | 687.15 | 18.88 |
| Other 19 | 116.40 | 12.20 | 12.24 | 284.26 | 17.85 |

Of the 44 cases including 24 microbenchmarks, reusable matching took
less time than Regpat in 42, Regexp in 32 and both in 30. One-shot
matching had the same counts. Regpat won on the trailing literal
`needle` and the unanchored end of `^a{1,128}b`. Regexp did especially
well on short records and repeated delimited fields. These counts
weight the cases equally. The driver deliberately probes several
different repetition strategies.

Compilation tells a different story. Median microseconds across the 44
cases were 0.272 for Regpat, 0.511 for a previously sized program,
0.781 with default capacity, 0.919 including sizing and 34.207 for
Regexp. Regpat compiled faster on all 44 cases. Sizing saves space and
needs another pass over the pattern.

### Measured storage in bytes

A separate probe measured the deepest modified byte on a fresh painted
stack and wrapped allocator calls. The table uses per-case medians
across the same 44 cases. Retained storage includes the sized program
and any reusable workspace or live heap requests. The combined column
adds retained and stack bytes for each case before taking its median.

| Engine | Retained | Additional match stack | Combined |
| --- | ---: | ---: | ---: |
| Reusable | 132 | 720 | 862 |
| One-shot | 84 | 704 | 814 |
| GNAT.Regpat | 96 | 1,320 | 1,388 |
| GNAT.Regexp | 1,446 | 232 | 1,678 |

No match made a measured heap or secondary stack request. Inputs,
reserved but untouched stack, allocator metadata and executable code
are excluded. These are observations on individual matches. They
give neither a worst-case stack bound nor total process memory.
For many retained patterns, the program sizes matter separately.
A bare `Program` reserves 24,624 bytes. Sizing produced 60–220 bytes
on these cases, before any workspace.

## Earlier experiments

The following results record earlier implementations and their own
workloads. They include optimizations that were subsequently replaced.

### Recursive search: traversal, ignore rules and parallelism

These measurements are about `spark-rg`'s front end rather than the simulator.
The corpus is a checkout of the SPARK 2014 sources, 1.8 GB on disk excluding
`.git`, of which both tools search 27,865 files and 147,197,715 bytes after
`.gitignore` filtering. It holds 10,904 directories and 24 ignore files, 41 of
whose rules sit in the root file and therefore apply to every path. Measured on
x86-64 Linux with 32 cores against ripgrep 14.1.0, page cache warm, best of
repeated alternating runs including process startup, pattern compilation and
I/O. `rg -j1` is shown as the single-threaded control.

| Stage | `-c zzqqxx .` | Traversal alone |
| --- | ---: | ---: |
| Baseline (`3efa603`) | 5020 | — |
| Ignore rules screened by required literals | 1526 | — |
| Walker asks the file system once per entry | 1181 | 453 |
| Files searched by a crew of tasks | **640** | 466 |
| `rg -j1` | 361 | 174 |
| `rg` | 59 | 39 |

Four fifths of the original time was traversal rather than matching: handed the
same file list directly, the baseline already finished in 857 ms. Of that,
ignore matching dominated, because every path ran every rule's automaton over
its whole length. Screening each rule by the runs of bytes its glob emits
literally makes rule count almost free: on a synthetic tree of 10,000 files,
40 root rules cost 510 ms before and 226 ms after, against 213 ms with no
ignore file at all.

Parallelism then pays what is left. Scanning scales until the traversal, which
is a single task, sets the pace:

| `-j` | 1 | 2 | 4 | 8 | 16 |
| --- | ---: | ---: | ---: | ---: | ---: |
| `-c zzqqxx .` | 1139 | 644 | 606 | 619 | 650 |

Two workers already hide the scan behind the walk, so the remaining distance to
ripgrep is traversal: 466 ms against 174 ms for `rg -j1 --files`, roughly one to
two `stat` calls per entry through portable Ada interfaces. The scan itself is
no longer the limit. Output is byte-identical at every `-j`, and identical to
`rg` on these patterns.

Per-pattern whole-tree medians, milliseconds, printing matches with `-n`:

| Pattern | `spark-rg` | `spark-rg -j1` | `rg -j1` | `rg` |
| --- | ---: | ---: | ---: | ---: |
| `zzqqxx` (no match) | 643 | 1135 | 371 | 62 |
| `Ada_Node` | 643 | 1139 | 366 | 61 |
| `Unbounded_String` | 641 | 1168 | 374 | 60 |
| `gnatprove` | 644 | 1208 | 408 | 64 |
| `Why3` | 637 | 1154 | 413 | 65 |
| `procedure\|function` | 712 | 1698 | 527 | 76 |

On one 24.6 MB file, where neither traversal nor parallelism applies, the engine
scans at a near-constant 390 MB/s whatever the pattern, against ripgrep's
3.5 GB/s on a literal and 0.9 GB/s on `e`, which no literal prefilter can
accelerate. The literal cases differ by 9 to 13 times and `e` by 2.2, so the gap
on realistic patterns is the SIMD literal prefilter rather than the speed of the
automaton. The current matcher uses byte and literal prefix filters.

Nothing here touches the library. The changes are confined to the command line
code, which has always been outside the SPARK proof boundary: a compiled
`Program` is read-only, every matching entry point has `Global => null`, and
each worker declares its own `Matcher`, so the crew shares no mutable state.

### Workspace reuse across records

Compared with `e283872` using the same GNAT Pro 27 release toolchain on x86-64
Linux. Each invocation uses `-hc`, including startup, compilation and I/O.
Values below are **before → after, in milliseconds**, taking the median of five
sequential runs after one warmup per binary. Execution order alternates and each
run checks identical exit status, stdout and stderr. No proof or test jobs ran
during these measurements.

Corpora:

- **Tiny:** 800,000 bytes, 400,000 one-byte `x` records.
- **Long `x`:** 13,721,708 bytes, 13,708 records of 1,000 `x` bytes.
- **Sources:** 13,716,226 bytes, 389,858 records from concatenated Ada and OCaml
  sources under the SPARK 2014 `src/` tree.
- **Refolded sources:** the same non-LF payload regrouped into 1,000-byte records;
  13,339,695 bytes and 13,327 records including the new delimiters.

| Tool | Pattern (states) | Tiny records | Long `x` records | Sources | Refolded sources |
| --- | --- | ---: | ---: | ---: | ---: |
| `spark-grep` | `zzqqxx` (7) | 24.89 → 19.63 | 23.94 → 22.23 | 46.98 → 40.84 | 26.45 → 23.79 |
| `spark-grep` | `a{0,50}zzqqxx` (107) | 555.39 → 536.38 | 42.70 → 40.70 | 1201.92 → 1197.83 | 726.21 → 728.23 |
| `spark-grep` | `a{0,250}zzqqxx` (507) | 2694.86 → 2625.06 | 116.97 → 110.94 | 5784.15 → 5707.92 | 3491.21 → 3470.29 |
| `spark-grep` | `zzqqxxa{0,250}` (507) | 62.43 → 20.13 | 24.99 → 21.98 | 84.85 → 40.35 | 26.94 → 24.13 |
| `spark-rg` | `zzqqxx` (7) | 25.17 → 20.36 | 22.14 → 23.04 | 43.75 → 39.88 | 20.62 → 23.15 |
| `spark-rg` | `a{0,50}zzqqxx` (107) | 556.03 → 535.71 | 40.72 → 42.10 | 1200.15 → 1210.13 | 721.70 → 723.90 |
| `spark-rg` | `a{0,250}zzqqxx` (507) | 2686.78 → 2631.72 | 113.82 → 111.49 | 5755.41 → 5672.62 | 3492.95 → 3477.31 |
| `spark-rg` | `zzqqxxa{0,250}` (507) | 65.43 → 20.37 | 23.61 → 24.10 | 81.27 → 40.21 | 22.97 → 23.16 |

The headline `a{0,250}zzqqxx` case improves only 2.6% in `spark-grep`, from
2.695 s to 2.625 s, or 6.74 to 6.56 microseconds per record. Its nullable prefix
activates a wide epsilon closure at each boundary. Retaining arrays removes
initialization but leaves closure construction, transition and acceptance visits.
The expected near-100-nanosecond headline was therefore not reached.

The control `zzqqxxa{0,250}` has the same 507 compiled states but a narrow entry
closure. On tiny records it improves from 62.43 to 20.13 ms (3.10×); `spark-rg`
improves from 65.43 to 20.37 ms (3.21×). The retained-workspace times are close to
the seven-state pattern, about 50 ns per record including process overhead.
On source records the same control improves from 84.85 to 40.35 ms in
`spark-grep`. This separates workspace size from active-set width and corrects
the earlier attribution of all bounded-prefix overhead to array initialization.
Long-record results include small changes in both directions; there is no
uniform throughput gain.

The 32-bit reset design retains the existing array element widths. Measured
`Matcher` storage is 224, 2,624 and 12,224 bytes at 7, 107 and 507 states,
respectively. Widening just the two stamp arrays to 64 bits would add 4,064 bytes
at 507 states, before alignment. Guarded saturation resets prove safety without
that expansion. Normal clearing costs O(1); reset work is amortized over about
2^31 generation advances per set. Initial closure can still cost O(states) per
record.

Reproduce by building `e283872` with the same toolchain and saving its binaries
as `before-spark-grep` and `before-spark-rg` in a separate directory, then run:

```sh
python3 tests/bench_workspace.py --before /path/to/before --after bin \
  --sources /path/to/spark2014/src --repeats 5 > workspace-results.json
```

The JSON includes every sample, corpus sizes and hashes, and executable hashes.
See [PROOF.md](PROOF.md) for the current workspace contract.

### Start-byte skipping

The start-byte filter and skip loop were compared with the committed sparse-set
baseline `355f448`, using the same release toolchain and sequential methodology
described below. Both binaries include CLI startup, compilation and record I/O.

| Case | Input | Before (ms) | After (ms) | Before / after |
| --- | --- | ---: | ---: | ---: |
| Literal miss, `needle` | 200,000 `x` bytes | 8.55 | 4.88 | 1.75 |
| Anchored dead, `^needle` | 200,000 `x` bytes | 7.93 | 5.26 | 1.51 |
| Nullable cycle miss, `(a?)*b` | 200,000 `a` bytes | 12.52 | 13.04 | 0.96 |
| Late match, `needle` | 200,000 `x` bytes then `needle` | 7.95 | 4.98 | 1.60 |
| Wide active set, `a{0,255}b` | 20,000 `a` bytes | 95.65 | 95.90 | 1.00 |
| Short records, `needle` | 20,000 one-byte `x` records | 5.75 | 4.50 | 1.28 |
| Anchored candidate bytes, `^needle` | 200,000 `n` bytes | 7.85 | 5.12 | 1.53 |
| End-only empty match, `$` | 200,000 `x` bytes | 8.17 | 5.43 | 1.50 |
| Live continuation, `a.*z` | `a`, 200,000 `x` bytes, then `z` | 12.46 | 12.63 | 0.99 |

Long misses and late matches improve by 1.5–1.8 times in this sample. The
anchored candidate-byte case confirms that interior positions can skip even
bytes which could begin a match at the first boundary. The end-only empty match
checks the benefit of scanning directly to the final boundary.

The cases with live continuations are roughly unchanged. One-byte records have
no interior bytes to skip, so their timing ratio does not establish a benefit
from skipping; it includes per-record and measurement overhead. The cached mask
and summaries add fixed storage
to each compiled program, and their construction adds work at compile time.
These measurements are not a general throughput guarantee.

### Generation-stamped sparse sets

The generation-stamped simulator was compared with commit `4c84e82`, using
release builds from the same GNAT Pro 27 toolchain on x86-64 Linux. Each case
runs `spark-grep -q` as a separate process, including startup, compilation and
record I/O. Results are medians of five sequential runs after one warmup per
binary; execution order alternates. Every run checks the exit status and output.

| Case | Input | Before (ms) | After (ms) | Before / after |
| --- | --- | ---: | ---: | ---: |
| Literal miss, `needle` | 200,000 `x` bytes | 51.46 | 8.28 | 6.21 |
| Anchored miss, `^needle` | 200,000 `x` bytes | 51.00 | 8.27 | 6.17 |
| Nullable cycle miss, `(a?)*b` | 200,000 `a` bytes | 53.16 | 12.86 | 4.13 |
| Late match, `needle` | 200,000 `x` bytes then `needle` | 51.18 | 8.30 | 6.17 |
| Wide active set, `a{0,255}b` | 20,000 `a` bytes | 69.65 | 97.86 | 0.71 |
| Short records, `needle` | 20,000 one-byte `x` records | 14.24 | 6.01 | 2.37 |

Each record ends in newline. Sparse and short-record searches improve in this
sample. The wide active set is about 41% slower: dense-list and stamp maintenance
can cost more than Boolean arrays when many states remain active. These are
end-to-end timings of a small synthetic corpus, not a throughput guarantee.

Workspaces are sized to the compiled state count. Initializing full-capacity
sparse workspaces instead caused a short-record regression during development;
the benchmark retains that case to make this cost visible. The local stamp,
dense and index arrays require more bytes per state than the previous Boolean
sets and worklist, so maximum-size programs still require more matching stack
space. Stack capacity is outside the proof boundary.

To reproduce, retain a release `spark-grep` from the baseline, build the current
release, and run without concurrent proof or benchmark jobs:

```sh
python3 tests/bench_sparse.py --before /path/to/baseline-spark-grep \
  --after bin/spark-grep > benchmark.json
```

The JSON includes raw samples, executable and input hashes, and platform details.

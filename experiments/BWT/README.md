# BWT experiment

Two executable SPARK Ada reference transforms, with their inverse laws proved
for every supported input.

- `Classical_Encode` returns the last column and a one-based primary row;
  `Classical_Decode` reconstructs the original string from that pair.
- `Bijective_Encode` uses Duval's nonincreasing Lyndon factorization and sorts
  the factors' rotations by their infinite periodic extensions (omega order).
  `Bijective_Decode` reconstructs factors from stable LF cycles and fills the
  output backwards. It accepts every supported last column, without metadata.
- `BWT.Search.Count` is backward search (FM-index count) on either last
  column. It is proved to count the circular occurrences of a pattern in S
  (classical), or its occurrences in the periodic words of S's Lyndon
  factors (bijective), for patterns up to twice the input length. It uses a
  naive rank, which scans the whole column for each pattern letter.
  `BWT.FM_Index` stores letter counts every 256 rows, at 4 bytes per input
  byte, and counts in O(|P| · 256) with the same guarantee.
- `BWT.Locate` lists the positions of those occurrences, each once, from a
  sample of every 32nd position per factor, by walking LF. It is proved for
  the bijective transform, and for the classical one on primitive input.
  `Classical_Sorted` and `Bijective_Sorted` return the sorted tables
  themselves, from which a locator is built.
- `BWT.Circular.Least_Rotation` finds the earliest offset of the least
  rotation of S, in linear time and constant space. `Canonical` returns
  that rotation, a key for circular sequences that does not depend on where
  they were cut. Both are proved against the rotation order.
- `BWT.Theorems` states and proves the classical decode-after-encode law and
  **both** bijective inverse laws: decode after encode, and encode after
  decode for an arbitrary last column. Together the latter two make the
  bijective transform a bijection on strings of each length.

Inputs are Ada `String` byte sequences with first index 1 and length at most
`BWT.Max_Length` (2**24). Results and working tables live on the stack, so
the practical limit is lower: a few hundred KiB with an 8 MiB stack. All 256 `Character` values are data. Empty strings
are supported; classical empty output has primary index 0. Normalize slices
before passing them to the API. Results always start at index 1. Classical
decode accepts any in-range index, but its inverse law concerns encoder output;
arbitrary last-column/index pairs need not be canonical encodings.

The core has no I/O, heap allocation, external library dependency or non-SPARK
escape. Both encoders sort rotations by prefix doubling. There are at most
⌈log₂ 2m⌉ rounds for a longest factor of m letters (m = n for the classical
transform), and doubling stops early once all ranks differ, or once a round
splits no class. A round is one stable bucket pass, O(n), until at most a
quarter of the rows are unsettled. After that it sorts only the u unsettled
rows, by comparison, in O(u log u) (Larsson and Sadakane). Encoding therefore
takes O(n log² n) time in the worst case, and O(n) space. On real text the
unsettled rows shrink quickly, and the sparse rounds cost little. LF is a
counting sort, so both decoders take O(n + σ) time and O(n + σ) space for an
alphabet of σ bytes. Duval itself is linear.

From this directory, with a matching Ada 2022 compiler/GPRbuild/GNATprove:

```sh
make test          # assertions enabled; includes independent definition oracle
make test-contracts
make flow
make prove         # every check, including the theorems; pinned GNATprove
make format-check
make bench         # production build: no contracts, no run-time checks
make bench-corpora # the same on public corpora (downloads them)
```

The Ada test harness uses the repository's ordinary-Ada `Test_Checks` package.
It exhausts all 9,841 words of lengths 0 through 8 over bytes 0, 128 and 255,
checking both encoders against an independent, materialized-rotation oracle.
The oracle obtains factors by repeatedly removing the least finite suffix,
instead of calling Duval. Tests also cover known vectors, periodic strings,
all byte values, and maximum-length blocks.

The complete proof is native SPARK. `Rotations.Common_Period` establishes
Fine–Wilf's sharp comparison bound by induction on the sum of the periods
of a finite prefix. `make prove` checks the original sources directly with
GNATprove, including this ghost body; no Lean installation or external
proof assumption is needed.

See [PROOF.md](PROOF.md) for how the proof is put together and
[AGENTS.md](AGENTS.md) for what to know before changing it.
[ROADMAP.md](ROADMAP.md) lists the planned work toward efficiency and
applications.

Algorithm references:
[Gil and Scott, A Bijective String Sorting Transform](https://arxiv.org/abs/1201.3077)
and [Kufleitner, On Bijective Variants of the Burrows-Wheeler Transform](https://arxiv.org/abs/0908.0239).

## Suffix and longest common prefix arrays

Projects that import `induced.gpr` can use `BWT_Induced.Suffixes` on ordinary
byte strings or collections of documents. Positions and ranks start at one.
For example, the three arrays for `banana` can be constructed as follows.

```ada
use BWT_Induced.Suffixes;
SA   : constant Positions := Suffix_Array ("banana");       --  [6, 4, 2, 1, 5, 3]
PL   : constant Lengths   := Permuted_LCP ("banana", SA);   --  [0, 3, 2, 1, 0, 0]
L    : constant Lengths   := LCP (PL, SA);                  --  [0, 1, 3, 0, 0, 2]
```

`Generalized_Suffix_Array (S, Stops)` takes one Boolean per input position.
A true entry terminates a document and contributes its empty suffix. The
byte at that position is ignored. All 256 byte values are available as data
elsewhere. For example, marking positions 3 and 6 in `"ab#ab#"` gives
`[3, 6, 1, 4, 2, 5]`. Equal suffixes occur in document order. Pass the
same mask to `Permuted_LCP (S, SA, Stops)` so prefix lengths end at document
boundaries. An empty mask selects ordinary suffix order. Both forms accept
empty input.

The constructors sort finite suffixes directly. They classify the text into
L and S suffixes, identify the LMS positions where the type changes from
L to S, and name the fragments between them. Equal fragment names are
resolved by sparse prefix doubling or by recursively sorting the reduced
text. Two induced passes then place the remaining suffixes.

Ordinary inputs use the original bytes and allow up to `BWT.Max_Length - 1`
positions. A nonempty mask must end in a stop and allows up to
`BWT.Max_Length - 257` positions, including document ends. A collection
of `d` documents uses `d + 256` alphabet symbols. Document ends take
the first `d` values in text order, followed by the data bytes. The
sorter uses 16-bit symbols through 65,280 documents and integers above
that. Working storage grows linearly and uses the stack.

PLCP first stores each suffix’s lexicographic predecessor in the result
array. Kasai’s text-order scan replaces each link with its exact prefix
length. After a nonempty match of length `h`, the next suffix can reuse
at least `h - 1` bytes. If the predecessor also advances one position,
the match is exactly `h - 1` and the scan can skip the next comparison.
LCP gathers the lengths in suffix order. Its first entry is zero.

Run `make test-suffixes` for the independent finite-string oracle,
`make test-suffixes-contracts` for executable contracts on small inputs,
and `make prove-induced` for the complete proof, including the sorter.

## Performance

`make bench-corpora` times the production build (`-O2 -gnatp -gnatn`, no
contracts) on the public corpora that suffix-sorting and BWT libraries are
benchmarked on: Silesia, Large Canterbury, the Gauntlet, Pizza&Chili and
bzip2's samples, cut to 1 MiB and 4 MiB. It downloads them on first use. The
figures below were measured on 2026-11-30 on an AMD Ryzen 9 3950X (Zen 2),
using GNAT/GCC FSF 16.1.0, one CPU, and the minimum of three repetitions.
There are 29 corpus prefixes at 1 MiB and 22 at 4 MiB.
Each one is the time taken here divided by a reference implementation's, as a
geometric mean over the corpora. Lower is better, and 1× is parity.

| Transform        | Reference                              | 1 MiB | 4 MiB |
|------------------|----------------------------------------|-------|-------|
| Classical encode | faster of libsais (on S·S) and bzip2   | 3.15× | 3.42× |
| Bijective encode | Bannai et al.'s linear-time BBWT       | 1.76× | 2.23× |
| Classical decode | libsais `unbwt`                        | 3.43× | 4.11× |
| Bijective decode | Bannai et al.'s `unbbwt`               | 1.12× | 1.15× |

All 51 prefixes matched the reference columns and decoded back to the
original bytes. Classical primary indices can differ on periodic input;
these alternative encodings were also checked by decoding. These are fresh
measurements against the pinned reference revisions below; changes from the
September measurements also include compiler and reference-version changes.

The encoders now consume sorted positions, keeping the sorted rotation table
ghost. Bijective second-key generation walks each factor as two contiguous
rank ranges, and sparse rounds separate factor navigation from rank reads.
Against commit `a434cc8`, alternating before/after runs on the same prefixes
gave 1.10× and 1.11× bijective speedups at 1 and 4 MiB; classical encoding
improved about 2% overall. All outputs, including classical primary indices,
were identical. These are aggregate gains: repeated 1 MiB `test1` runs still
took about 6–7% longer. At 4 MiB, peak process memory on `dickens`, `abba`
and `dna` fell from about 310 MiB to 262 MiB. The initial factor table remains
runtime data. The decoders did not change; their fresh ratios above should
not be attributed to this encoder optimization.

`make bench-corpora` reports this project's timings. `make bench-reference`
builds libsais, bzip2 1.0.8 and Bannai et al.'s BBWT under ignored
`obj/reference`, then compares outputs and reports CSV timings on the cached
1 MiB and 4 MiB corpora. It uses the minimum of three runs per operation,
pinned to one CPU, excluding file I/O. Classical columns must match; differing
primary indices must still decode to the original. Both bijective columns and
all decoded outputs must match byte for byte. Git revisions of the references
are pinned in the build script and printed during the build. A C/C++ compiler
with OpenMP support is required. bzip2's bucket representation cannot handle
4 MiB, so only libsais supplies the classical reference at that size. Run on
an otherwise idle machine:

```sh
make bench-reference > obj/reference-results.csv
python3 bench/reference/summarize.py obj/reference-results.csv
```

To compare two production encoder builds on the cached corpora, with exact
output checks and alternating binary order:

```sh
python3 bench/reference/compare_encoders.py /path/to/before/bwt_file bin/bench/bwt_file > obj/encoder-comparison.csv
```

The Fine–Wilf optimization affects `Rotations.Less`, which the production
prefix-doubling encoders do not call. `bin/bench/time_less` (built with
`reference.gpr`) separately times tied and mismatching rotation comparisons.
[ROADMAP.md](ROADMAP.md) records how each figure was reached.

### Induced-sorting trial

The opt-in [circular induced sorter](induced/README.md) implements bijective
encoding in SPARK. Its full `Is_Bijective_BWT` contract, safety checks and
termination now prove natively, including the recursive integer sorter.
There are no assumptions or external proof bridges. The public API still
uses prefix doubling.

The 2026-12-01 comparison after the native proof refactoring uses the same
51 prefixes, matching production builds, one pinned CPU and the minimum of
three calls per input. Geometric means are:

| Size | Speedup over doubling (higher is better) | Time / C++ BBWT reference (lower is better) |
|---|---:|---:|
| 1 MiB | 1.88× | 0.93× |
| 4 MiB | 2.04× | 1.05× |

All columns match both implementations, and both inverses recover the input.
The gain is concentrated on difficult inputs: 4 MiB `abba` is 8.23× faster.
There are regressions: 4 MiB `x-ray` takes 1.32× the doubling time, and a
separate seeded-random-byte input takes 1.68×. The synthetic inputs are not
included in the table's geometric means. Peak process memory on 4 MiB
`dickens`, `abba` and `dna` falls from about 262 MiB to 91–101 MiB; the C++
reference uses 37–42 MiB on those inputs.

`make test-induced` runs the prototype comparisons with runtime checks;
`make test-induced-contracts` also executes ghost contracts on small inputs;
`make bench-induced` reproduces the three-implementation CSV comparison.
`make prove-induced` checks the complete native proof, including every core
and induced source. See the [proof map](induced/README.md#functional-proof)
for the ordering, reduction and emission arguments.

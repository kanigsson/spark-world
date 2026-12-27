# spark-diff, spark-patch and spark-merge

Compare two revisions with `spark-diff` or combine two revisions of a common
base with `spark-merge`. Apply unified or Git text patches with `spark-patch`.

The two-way diff library proves the roundtrip postcondition

```ada
Apply (S (1 .. Last), A) = B
```

Here `S` and `Last` are the outputs of `Diff (A, B, ...)`. The theorem covers
both successful bounded Myers searches and the whole-sequence replacement used
when the distance budget is exhausted. When `Minimal` is true, a second proved
theorem establishes that no valid script for the same inputs has fewer
insertions and deletions.

## Build and use

Requires a matching GNAT/GNATprove toolchain with Ada 2022 support and GPRbuild, plus a C compiler for the CLI filesystem adapter.
The library has no third-party dependencies. Build the CLI and tests with:

```sh
make build
bin/spark-diff old.adb new.adb
bin/spark-diff -U 5 --label a/file.adb --label b/file.adb old.adb new.adb
bin/spark-diff --max-distance 512 old.txt new.txt
bin/spark-diff -q old.txt new.txt
bin/spark-diff --patience old.adb new.adb
bin/spark-patch old.adb change.diff > restored.adb
git diff --no-renames BASE TIP | bin/spark-patch --directory checkout -
bin/spark-merge base.adb left.adb right.adb > merged.adb
```

`--minimal` computes a shortest script over the line IDs. Its default
Myers search depth grows with the shorter input, up to 4,096 edits,
with a 4 MiB budget for the traceback table. If the length difference
alone rules out that depth, or the search exhausts it, the engine uses
linear-space Hirschberg. See [the depth policy](../../experiments/sequence_diff/README.md#algorithms-and-proofs).

An explicit `--max-distance N` (0 through 4,096) overrides that policy,
including the table budget. The depth can change where equally short edits
land on repeated lines. Use `--minimal --max-distance 256` to reproduce
the earlier tie placement. The default bounded mode still uses 256 edits.

`--patience` retains an ordered chain of lines unique on both sides.
`--histogram` uses rare lines to anchor matching runs. Both apply the same
rule recursively between anchors and produce a replayable script. Hunk
placement can differ from Git. Select at most one of these modes or
`--minimal`. The readable modes use their own search depth for anchorless gaps.

Unified output is the default; `-u` is also accepted. `-U N`, `-UN`, and
`--unified=N` set context, `--label TEXT` supplies each header label in order,
`--` ends options, and one input may be `-` for stdin. See `--help` for bounds.
Exit status is **0 identical, 1 different, 2 trouble**. Unknown options are
errors. This is a text-file comparator; NUL bytes are rejected. It does not
implement recursive comparison or whitespace ignoring.

Lines retain their LF bytes; CR, UTF-8, other non-NUL bytes, and an unterminated
final line are preserved exactly. Missing final newlines are represented by
standard unified-diff markers. Tabs and newlines in paths require safe explicit
header labels. Inputs are opened only for reading. The distinct executable name
avoids replacing the system `diff` on PATH.

## Following one line

`spark-diff --line N OLD NEW` reports every way a shortest insertion/deletion
script can consume line N of OLD. Line numbers start at 1. Equality includes
the line ending. The command keeps the usual exit codes, including 1 when
the files differ.

For example, from the repository root, try the change that added
`Batch_Effect` to the editor.

```sh
dir=$(mktemp -d)
git show d0aa318^:apps/shx/src/transactions.ads > "$dir/old"
git show d0aa318:apps/shx/src/transactions.ads > "$dir/new"
apps/spark_diff/bin/spark-diff --line 81 "$dir/old" "$dir/new"
```

```text
ambiguous distance 133
keep 82
keep 99
```

Both lines read `then Unchanged`. Line 82 is in the original function
and line 99 is in the new one. Either match gives the same minimum cost.
To see why, run the command again with `--witness 82` or `--witness 99`
to emit the corresponding unified patch.

A **forced** line has one destination in every shortest script. An
**ambiguous** line always survives with multiple possible destinations.
An **optional** line may survive or be deleted. A **deleted** line never
survives. Each `delete after J` gives a possible deletion after J lines
of NEW, including zero. Use `--witness 0` for a patch using the earliest
possible deletion. An impossible request exits 2 without a patch.

The [classifier](../../experiments/sequence_diff/README.md#which-matches-are-forced)
uses quadratic time and linear workspace for one line. Its conclusions
concern exact line matches across all shortest scripts. Semantic identity,
moves and the placement chosen by Git are separate questions.
[Line_Query](cli/line_query.adb) assembles a requested witness from two
shortest scripts, checks its replay relation and cost, and passes it to
the checked renderer. The CLI rejects a rendering fallback that would
lose the selected placement. Witness assembly is tested outside SPARK.

## Following all lines

Run `spark-diff --all-lines OLD NEW` for a single report in source order.
For example, comparing two lines `a b` with the five lines `a a b a b`
gives the following output.

```text
distance 3
line 1 ambiguous keep 1-2 4
line 2 ambiguous keep 3 5
```

Ranges are inclusive. Each choice applies independently. In this example,
keeping line 1 at 4 rules out keeping line 2 at 3. A row such as
`line 2 optional keep 1 delete after 0-1` permits keeping the line at 1
or deleting it before or after the first target line. An empty source
produces just the distance. To obtain a witness for one of the choices,
use `--line N --witness J`.

For similar files the CLI first runs a bounded Myers search. When it
finds distance D, every shortest script stays within D + 1 diagonals.
Both grid sweeps and row reporting visit only that band. Repeated lines
at either end keep all their possible matches.

For M source lines and N target lines the band needs two bytes per
cell in (M + 1) × (D + 1) cells. The search budget limits this allocation
to the smaller of 256 MiB and the size of the full packed table. If the
band would be too wide, the CLI uses the full table with two bits per
cell in M × (N + 1) cells. If neither fits, use `--line N` for a single
query with two score rows. Both commands compare the same exact line
bytes and use the usual diff exit codes.

## Tracing a line in Git

After `make build`, run the experimental Python 3 driver from inside
the repository to inspect. Use a repository-relative path. For example,
from the root of spark-world run

```sh
apps/spark_diff/spark-trace apps/spark_diff/cli/spark_diff_cli.adb \
  --at 82033ae --line 81
```

```text
apps/spark_diff/cli/spark_diff_cli.adb:81 at 82033ae3d7da (first parent)
  82033ae3d7da  81 -> origin or parent 80
  f84117ef72c6  80 -> origin
multiple 82033ae3d7da f84117ef72c6
```

Line 81 could have been added in the first commit shown or inherited
from line 80 of its parent. An origin is the commit where the line can
first appear on this branch under some choice of shortest scripts.
Exact bytes include line terminators. The driver follows only the first
parent, skips unchanged blobs and stops at a path addition, including
a rename into the path. A merge can therefore be an origin.

The default revision is `HEAD`. Repeat `--line N` to ask independent
one-based queries that share the comparison at each revision. Use
`--json` for full commit IDs and the sets of possible lines before and
after each step. The last result per query is one of the following.

- `unique` means every possible lineage ends at the same commit.
- `multiple` lists all possible origin commits, newest first.
- `unresolved` retains any known origins and the remaining positions.
  The driver reached `--limit` (default 256 path revisions), a shallow
  boundary, a binary parent, a file type change or the table size cap.

The driver exits 0 for a report, including unresolved queries, and 2
on errors. Git traversal, process I/O and presentation are outside the
[SPARK and Lean proofs](../../experiments/sequence_diff/lean/README.md).

### Batch protocol

`bin/spark-diff --follow CHILD PARENT` reads one nonempty space-separated
set of child line numbers per stdin row. Each set describes alternative
positions of **one** line. For every row it prints `origin` if deletion
is possible or `keep` otherwise, followed by the sorted union of possible
parent lines. Thus `origin 1 2` allows either stopping here or continuing
at 1 or 2. All rows share the same band or full table. Both inputs must
be files. Exit codes are 0 for equal files, 1 for differences and 2 for
errors.

## Applying unified patches

`spark-patch [--] OLD PATCH` writes the result to stdout. Either operand may
be `-` for stdin. Exit status **0** means applied, **1** means the patch was
rejected, and **2** means an argument, I/O, or input-size error. A rejected
patch produces zero stdout bytes, even if its last hunk failed. Header names
and timestamps are metadata. Only the explicit input paths are opened.

The CLI also accepts one ordinary `git diff` file section with default
`a/` and `b/` prefixes, including output from `git diff --no-index`.
The Git header and unified file labels must agree. The strict applicator
checks the content at the declared positions. Git object IDs are metadata
and provide no base-file authentication.

The underlying single-file unified format is as follows.

- An empty patch copies the source verbatim. A nonempty patch starts with two
  LF-terminated header lines beginning with `--- ` and `+++ `, each with a
  nonempty remainder. At least one hunk follows.
- Hunk headers have the form `@@ -start[,count] +start[,count] @@` with an
  optional space and section text. Counts default to one. A nonempty range
  starts at line one or later. A zero-length range names the number of preceding
  lines, including zero at the start of a file. At least one range has positive
  length.
- Old and new ranges must be ordered and separated by the same number of
  untouched lines. Each context or deletion line matches the source at its
  stated position, including its line ending. Each addition supplies literal
  target bytes. Both declared counts must be exhausted exactly.
- The English `\ No newline at end of file` record marks the preceding
  nonempty line as incomplete on the sides it belongs to. CR and high bytes
  are payload. The text profile excludes NUL. Preambles, binary or multi-file
  patches, and relocation or fuzz are outside this grammar.

On GNAT with a 32-bit Integer the applicator accepts up to 268,435,455 bytes
per operand. The generator accepts up to 67,108,799 bytes per input file,
which leaves room for a complete replacement including line prefixes and
both missing-newline markers.

### Applying a patch to a directory

`spark-patch --directory ROOT PATCH` applies a batch beneath an existing
directory. Use `-` for the patch on stdin. The directory can be an ordinary
checkout or a directory without Git. This command edits working files and
leaves the Git index alone. Success produces empty stdout.

* Git text patches support regular-file edits, creation, deletion and changes
  to the executable bit, including empty-file and mode-only sections. Use
  `git diff --no-renames` to represent moves as deletions and additions.
  Binary patches, symlink changes, submodules and Git rename/copy records
  are rejected.
* Plain unified sections can be concatenated. Use the same root-relative
  label on both sides or a matching `a/path` and `b/path` pair. A
  `/dev/null` label denotes the missing side of a creation or deletion.
  Quoted Git paths and tab-separated unified timestamps are supported.
* Each destination occurs once. Paths must stay beneath the root and may
  not traverse symlinks, a `.git` directory or another patched file.
  Required parent directories are created for additions. Existing regular
  files retain their ordinary permission bits, subject to explicit Git
  executable-bit changes.
* The command checks every hunk against the input files and keeps the results
  in memory before creating directories or changing files. It stages new
  contents and backs up originals on the root filesystem before publishing.
  A rejected patch exits **1**. An I/O error exits **2**. An installation
  error triggers rollback. A rollback error reports the backup directory.
* Directory mode requires a Unix host. Publication uses directory descriptors and a lock shared by
  `spark-patch` processes targeting the same root. Run it on one filesystem
  with other writers paused. Each replacement is atomic at the file level.
  Concurrent readers or a process crash can observe a partially published
  batch. Replaced files get new inodes.

### What the byte-level proof covers

`Unified_Rules.Step` specifies how to consume a file header, a hunk header,
a body record, or an unchanged source line. Its actions identify exact source
or patch slices. The recursive ghost functions `Interpret` and `Byte_At`
define the acceptance decision, output length, and byte at each position.
The iterative `Unified_Patches.Apply` proves equality with that specification
for arbitrary bounded patch bytes, including rejected inputs.

The diff engine proposes a layout for the requested context width.
`Unified_Diff_Output.Render` checks that proposal against both original byte
strings, without allocating a second target buffer. It returns a matching
proposal verbatim. If the layout is invalid or exceeds the patch bound, it
writes a single whole-file replacement. That constructor has a separate proof
covering the emitted decimal ranges, row tags, EOF markers, and all payload
bytes. Its generic fallback labels are `old` and `new`.

`Lemma_Roundtrip` calls the shipping renderer and applicator and asserts both
successful application and equality of the reconstructed bytes with the
target. Its preconditions allow **any** bounded proposal. Hash equality,
line IDs, and hunk grouping are therefore outside the assumptions of the
byte reconstruction theorem. The sequence engine's minimality theorem remains
a separate property of its edit script.

## Three-way merge

`spark-merge [--] BASE LEFT RIGHT` reads its three inputs and writes the
result to stdout. One operand may be `-` for stdin. Exit status **0** means a
clean merge, **1** means the output contains conflicts, and **2** means trouble.
The CLI accepts up to 8,388,607 bytes per input on GNAT with 32-bit Integer and
rejects NUL. An unchanged side gives the other side verbatim. Identical
revisions give one verbatim copy.

The alignment distinguishes each base line from the gaps immediately before
and after it. For example, take the three lines `A B C`. If the left revision
deletes `B` and the right inserts `X` after `B`, the result is `A X C`.
If the right replaces `B` with `X`, the result has a conflict over `B`.
Different insertions in the same gap conflict. Identical insertions appear
once. Repeated lines may admit several alignments, and the selected alignment
determines which edits overlap. Git can group adjacent edits differently.

Conflicts contain the left, base and right slices under fixed diff3 markers.
Clean regions preserve their exact bytes, including CRLF, non-UTF-8 bytes and
an unterminated final line. The renderer adds LF where a marker needs to
start on a new line. The structured API retains the original slices even
when a marker requires that extra LF.

```ada
declare
   Result : constant Text_Merges.Merge_Result :=
     Text_Merges.Merge (Base, Left, Right);
begin
   -- Result.Bytes contains the full output. Result.Conflicted is the status.
   ...
end;
```

For structured results, use `Merge_Paths.Plan`. Each pair of consecutive
points gives the consumed byte offsets in all three inputs. Slice from the
previous offset plus one through the current offset. Coincident points give
empty slices and can be skipped. `Text_Merges.Decision` classifies each
region. `Measure` gives its output offsets and `Render` writes into a supplied
buffer. The public contracts establish all of the following.

- The path begins at zero, ends at the three input lengths, and moves forward
  on every coordinate. The region projections therefore cover each file once,
  in order, even if the merge conflicts.
- Each kept pair consists of byte-equal whole lines. Hash collisions are
  resolved by comparing the original bytes. `Merge_Cuts.Model` specifies the
  legal boundaries from the selected matches. The joint path visits every
  boundary legal on both sides.
- `Matches_Plan` relates the returned bytes and conflict flag to that path.
  Every output byte belongs to the specified rendering of its region. A
  conflict occurs exactly where all three slices differ pairwise. A one-sided
  edit survives verbatim even if another region conflicts. `Lemma_Region`
  exposes that guarantee for any individual output slice.

Alignment uses the existing Myers search through 64 edits and Hirschberg
beyond that depth. The latter can take quadratic time. The algorithm keeps
in-memory line and region tables. The CLI sizes a worker stack for their
temporary storage. Library callers merging large files must also provision
storage. The proof covers the byte-buffer operations under their public
bounds. Command-line handling, allocation by the runtime, and OS I/O are
outside that proof.

### Does another shortest alignment change the result?

The experimental `--analyze` mode varies both alignments, keeping the
same merge policy. Suppose the base has two identical increments. The
left side deletes one and the right inserts a doubling between them.

```sh
d=$(mktemp -d)
printf 'X := X + 1;\n' > "$d/left"
cat "$d/left" "$d/left" > "$d/base"
{ cat "$d/left"; echo 'X := 2 * X;'; cat "$d/left"; } > "$d/right"
set -- "$d/base" "$d/left" "$d/right"
bin/spark-merge --analyze "$@"
bin/spark-merge --analyze --witness=clean-1 "$@"
bin/spark-merge --analyze --witness=clean-2 "$@"
bin/spark-merge --analyze --witness=clean-2 --left-patch "$@"
```

Both merges are clean. The two witnesses put the doubling on opposite
sides of the surviving increment. The patch shows which increment the
left alignment removed. The ordinary merge still picks one alignment.

| First line | Clean byte strings | Can conflict |
| --- | --- | --- |
| `unique` | One | No |
| `ambiguous` | Two or more | No |
| `conditional conflict` | One | Yes |
| `ambiguous, conditional conflict` | Two or more | Yes |
| `inevitable conflict` | None | Yes |

The report counts pairs of longest common subsequence alignments, with
a lower bound at 2⁶³−1. It also gives the number of transitions visited
and peak states in a layer. Identical sides or an unchanged side trigger
the usual whole-file rule and print `shortcut` instead of counts.

Request `--witness=clean-1`, `--witness=clean-2` or `--witness=conflict`
for the merged bytes. Add `--left-patch` or `--right-patch` to obtain
that witness's unified patch from the base to one side. Witness numbers
choose examples and have no priority. Neither has to match the default.

Analysis exits 0 for a report or requested witness, including a conflict.
Missing witnesses, errors and resource limits give exit 2. The default
`--limit=1000000` bounds vertices per side including the end sentinel
and, separately, the sum of successor candidates scanned and joint
transitions. Larger budgets can consume considerable time and memory.
Independent ceilings allow 2²⁰ vertices per side including both sentinels,
2²⁰ states per layer, and 2²³ entries each for match and output back
links. The 256 MiB correspondence table limit applies per comparison.

The [algorithm and study](../../experiments/sequence_diff/MERGE.md)
explain the scope. The new search is ordinary Ada. It uses the proved
correspondence, merge and rendering operations. SPARK also checks recovered
alignment witnesses against their supplied distances. Lean proves
classification and exact membership for a layered graph model. The
mapping from the CLI to that graph is manual. Classification concerns
exact line bytes and says nothing about the programmer's intent.

### Can the merge policy produce this file?

```sh
bin/spark-merge --explain base left right result
bin/spark-merge --explain --left-patch base left right result > left.diff
bin/spark-merge --explain --right-patch base left right result > right.diff
```

Exit 0 means a pair of shortest alignments produces the exact result,
including line endings. The report says `explained clean` or
`explained conflict` according to the witness. Conflict bytes use
spark-merge's fixed markers. The two patch commands select the same
witness for unchanged inputs. Exit 1 reports the first impossible byte,
one-based. The position after the last byte represents a premature EOF.
A failed patch request prints no patch. Errors and exhausted limits exit 2.

The ordinary merge supplies a quick positive test. On a miss the search
keeps every reachable length of a matching output prefix at each state.
It can therefore find a result beyond the two clean examples reported by
`--analyze`. The same `--limit=N` applies to that search. A successful
explanation establishes compatibility with this policy. It cannot
recover the actual choices or manual edits that produced a file.

To inspect a recorded two-parent Git merge with alternatives inline, use
[`spark-review --merge REV`](../../apps/spark_review/README.md#reviewing-a-merge).
It shares this analyzer and performs the recorded-file check in memory.

### Where are the independent choices?

```sh
bin/spark-merge --regions base left right
bin/spark-merge --region=2 --witness=clean-1 base left right
bin/spark-merge --region=2 --witness=clean-2 --left-patch base left right
```

A row such as `region 2 base 3 2 left 2 1 right 4 3 ambiguous` means
skip three base lines and take two, skip two left lines and take one,
skip four right lines and take three. Numbers start at region 1.
A zero count denotes an insertion gap. Witness bytes and patch line
numbers are local to the listed slices. Use the **same** region and
witness for both patches.

Each boundary is a base line that every shortest alignment keeps at
one fixed position on each side. The line itself is excluded. Choices
between consecutive boundaries can be combined independently. The list
omits regions with one clean result and no conflict. An earlier inevitable
conflict does not hide later alternatives. A whole-file equality shortcut
gives an empty list. Inside a region, equal slices still use the original
file's alignment choices. A fresh merge of just those slices could take
a shortcut. Listing all regions can exceed the search budget even if
whole-file classification succeeds. Exit 2 gives no partial list.

## Library API

The engine is a natural-number instance of the
[generic sequence diff library](../../experiments/sequence_diff/).
Import `spark_diff.gpr` and `with Spark_Diffs`. A sequence contains natural-number
symbols: assign equal IDs **if and only if the underlying elements are equal**.
The same API can compare interned lines, tokens, or byte values.
`Line_Interning.Intern` classifies complete lines across both inputs. Its
functional postcondition proves ID equality if and only if the complete byte
slices are equal, including LF, CRLF and missing final terminators. Hashes only
select a bucket; all collisions are resolved by byte comparisons. Names identify
the first occurrence in old-then-new order. The CLI allocates the arrays and
copies the proved names; allocation and OS I/O remain outside the proof.

```ada
A : constant Sequence := [10, 20, 30];
B : constant Sequence := [10, 40, 30];
S : Script (1 .. A'Length + B'Length);
W : Workspace (0 .. 8, -8 .. 8);
Last : Natural;
Minimal : Boolean;
-- ...
Diff (A, B, W, S, Last, Minimal);
pragma Assert (Apply (S (1 .. Last), A) = B);
```

All arrays use a lower bound of one, including empty arrays. The workspace has
rows `0 .. Budget` and columns `-Budget .. Budget`. Input lengths are at most
`Max_Length`; the output script buffer has exactly `A'Length + B'Length` slots.
Only `S (1 .. Last)` is the script. Workspace contents need no initialization.
When `Minimal` is true, the workspace retains the checked lower-bound certificate
used by the minimality theorem. The caller supplies storage for the bounded
search. `Apply` returns an array whose result storage is managed by the Ada
runtime. Exact traceback, readable diff and line correspondence allocate
and release their large scratch arrays on the heap.

Each `Keep`, `Delete`, or `Insert` includes the consumed source/output counts
before that edit and an expected or inserted symbol. Scripts carry insertion
values, so `Apply` needs no reference to the target sequence. Before applying an
external or modified script, call `Valid (A, S)` and reject `False`.
`Apply` requires this predicate; it does not parse unified text. Validation
requires complete ordered consumption, exact expected source symbols, and
contiguous output. A different source is acceptable only when all expected
symbols still match. There is no fuzzy matching or partial application.

Myers searches increasing insertion/deletion distance with an `O(Budget²)`
trace and worst-case `O((|A| + |B|) * (Budget + 1) + Budget²)` work. The CLI's
default budget is 256 (about 0.5 MiB of trace storage). Every candidate script
is checked by `Describes` before acceptance. Exhaustion or a rejected candidate
produces all deletions followed by all insertions, with the same proved
roundtrip. Having accepted a candidate, the library completes and checks an
upper-frontier certificate excluding every cheaper path. `Minimal = True` therefore certifies
shortest-edit optimality. This adds a scan of the workspace and checks `O(D²)`
certificate cells, with additional matching-run traversal at clipped boundaries.
It uses the existing workspace. A rejected certificate does not trigger fallback:
the accepted script is returned unchanged, and only the optimality claim is
withheld. A fallback may produce a large diff and may itself happen to be
shortest; `Minimal = False` makes no optimality claim.

`Lemma_Minimal (A, B, S, Alternative, W)` is the public ghost theorem. Given two
scripts that satisfy `Describes` and the certificate guaranteed by `Diff` when
`Minimal` is true, it proves:

```ada
Edit_Cost (S) <= Edit_Cost (Alternative)
```

`Alternative` is arbitrary; it need not come from this implementation. Keeps
cost zero, and each insertion or deletion costs one. See
[docs/minimality.md](docs/minimality.md) for the proof argument. The separate
claim that every optimum within the budget produces `Minimal = True` remains
tested against an independent dynamic-programming oracle, not formally proved.

## Verification

```sh
make build
make flow
make prove
make test
make test-contracts
```

The proof target covers every unit in `src/`, the instantiated sequence
algorithms and their standalone helpers, and the Ore dependencies listed in
the Makefile. GNATprove FSF 16.1.0 discharged 6,848 checks with zero unproved or justified checks.
GNATprove checks runtime safety,
initialization, dependencies, termination, and functional contracts. `Valid`
defines legal complete scripts. `Describes` relates each emitted symbol to the
target. Executable `Apply` proves that its result satisfies that relation; the
ghost `Unique` lemma proves that two results described by the same script are
equal. `Diff` uses this lemma to prove the actual `Apply` roundtrip postcondition.
The minimality proof inducts over an arbitrary competing script and shows that
every prefix costing less than the certified bound stays behind its frontier.
The target is excluded from all those frontiers, so the competitor cannot be
cheaper. There are no assumed lemmas, imported axioms, suppressed proof checks,
or unproved bodies in the library. Proof-context annotations keep quantified
certificate definitions opaque where only their contracts are needed; each
supporting lemma is proved.

The CLI calls the proved line interner. Its dictionary construction, witness
assembly, layout proposal, file I/O and option handling are ordinary Ada. The Git envelope parser and directory planner also live in
`cli/`. The POSIX filesystem operations live in `cli/patch_files.c`. These
layers are covered by integration tests. The SPARK contract applies to each
unified payload supplied to `Unified_Patches.Apply`.
Interoperability tests apply generated diffs with
`spark-patch`, GNU `patch --fuzz=0`, and `git apply` in temporary directories.
The applicator suite also consumes GNU `diff` output and hand-authored malformed patches. Core tests
exhaust short sequences and all relevant budgets, compare against an independent
minimum-edit oracle, replay scripts independently, and reject malformed scripts.

`Text_Diffs.Compare` composes byte splitting, collision-safe interning and the
readable diff engine. Its contract connects the selected histogram policy to
an ordered path through the original byte strings: every keep compares equal
complete byte lines, and the path consumes both files. Caller-owned arrays
make storage limits explicit; the interner owns and releases its scratch
arrays on the heap. This theorem does not assert global shortestness.

# spark-review

A local, pager-style Git diff viewer. It computes line diffs in SPARK and
shows Ada/SPARK, Python and OCaml syntax in the foreground, with subtle red and
green backgrounds for removed and added lines. Dark and light palettes keep
syntax and change polarity independent. It is a separate executable from
`spark-diff`, which remains the patch generator.

```sh
make build
bin/spark-review                       # index against tracked working files
bin/spark-review --staged              # HEAD against index, including unborn HEAD
bin/spark-review HEAD                  # HEAD against working files
bin/spark-review --commit              # changes introduced by HEAD
bin/spark-review --commit HEAD~2 -- src  # that commit's changes under src
bin/spark-review HEAD~2 HEAD~1 --diff=myers
bin/spark-review OLD NEW -- src        # two revisions, restricted paths
bin/spark-review --repo /path/to/repo
bin/spark-review --no-index old.adb new.adb
bin/spark-review --no-pager --color=always | less -R
```

`--commit [REV]` shows the commit subject and body above the diff in both
the pager and plain output. Press `}` to jump to the first file. An empty
commit still shows its message and returns 0 with `--exit-code`. A path
filter that matches no changes produces no output.

The diff compares the selected commit with its first parent. For a merge
this shows what the merge brought into the first parent's branch. For a root
commit the comparison starts from the empty tree.

`--diff=patience|histogram|myers` selects the line diff algorithm for any
comparison. Histogram is the default and anchors on rare matching lines.
Patience anchors on an ordered chain of unique matches. Myers computes a shortest
edit script, using linear-space Hirschberg beyond its traceback budget.

The native pager starts automatically when stdin and stdout are terminals.
`--no-pager` prints to stdout; `--color=auto|always|never` controls ANSI styling.
Auto color respects `NO_COLOR` and `TERM=dumb`. `--theme=dark|light` selects the
coordinated palette (default light). `-U N`, `-UN` and `--context N` set context.
Use `--` before Git path filters, or before filenames beginning with `-` in
`--no-index` mode. Neither Git state nor input files are modified.

Pager keys: arrows or `hjkl`, space/`b` for pages, `d/u` for half pages,
`g/G` for the ends, `/` for literal search, `n/N` for the next/previous match,
`[/]` for hunks, `{/}` for files, and `q` or Escape to leave. Resizing preserves
a clamped viewport. Search accepts UTF-8 and handles a final-page match that
cannot be placed at the top. Ctrl-C also leaves the pager.

Both revisions are lexed in full, independently, before selecting hunks.
Python triple strings and OCaml nested comments and quoted strings therefore
retain their state even when the opening delimiter is outside the displayed
context. Token choices are lexical, with Silver verification; this is not a
parser or semantic source comparison. Other recognized extensions retain the
explorer's lightweight lexical policy, and unknown files remain plain.

Source C0 controls (except tabs) and DEL are displayed as `\xNN`; CRLF therefore
shows its CR explicitly. Missing final newlines have a separate marker. The
output is a human review document, with visible escaping, rather than an
applicable patch. Use `spark-diff` to generate patches. Binary, mode-only,
rename and submodule/unmerged changes have metadata summaries. Untracked files
are excluded from Git comparisons.

Limits are explicit: 8 MiB per file, 64 MiB per display document, 10,000 context
rows, and the pager's bounded horizontal coordinate (100,000 columns). Terminal
width classification follows Tui's documented curated tables. The terminal
driver replaces a wide head clipped in the final column with U+FFFD.
Exit status is 0 for a completed view, 2 for trouble; `--exit-code` returns 1
when the view contains changes. Input/comparison errors are reported before a document is written.

## Proof scope

The following are functional SPARK contracts, proved without assumed lemmas or
suppressed checks:

| Component | Guarantee |
| --- | --- |
| `Text_Lines`, `Line_Interning` | Exact byte-line boundaries and ID equality iff complete line bytes are equal, including terminators; hash collisions are covered. |
| `Text_Diffs.Compare` | A complete ordered path through both byte buffers, equality of every kept byte line, retention of the selected Histogram or Patience anchors, and minimum insertions plus deletions in Myers mode. |
| `Diff_Hunks` | Exactly the requested context around edits, partitioned into maximal ordered runs, without lost or repeated rows. |
| `Review_Text` | Exact control-byte escaping and source-row images, including prefix and final-newline status. |
| [`Review_Assembly.Diffs.Build`](src/review_assembly-diffs.ads) | Given a byte path from `Text_Diffs`, select exactly the requested hunks and produce the file headers, range headers, source rows and missing-newline markers in order. |
| [`Review_Assembly.Assemble`](src/review_assembly.ads) | Escape the message line by line, highlight the first row as metadata, add a blank separator for a nonempty message, and append each supplied file block once in order. The pager buffer contains each row followed by LF up to the byte limit. |
| `Review_Navigation` | Exact scrolling and structural jumps; nearest literal match, including repeated-search exclusion and complete failure results. |
| `Review_Style` | Style updates preserve glyphs and the specified frame. |
| `Tui.Text`, `Tui.UTF8`, `Tui.Width`, `Tui.Pager` | Exact line partition and owned-document construction, strict UTF-8 decoding/encoding, width-table membership, viewport motion, literal search and every rendered cell. |
| `Tui.Input`, `Tui.Surface.Diff` | Exact key-decoder transitions and flush behavior; complete, unique row-major frame changes. |

Histogram and Patience prioritize anchors and can produce more edits than
Myers. Their anchor choices can differ from Git's. Width correctness is relative
to the shipped tables. The remaining app-kit/pane APIs
are outside this viewer's computational path and retain their documented scope.

The row models include text, file and hunk markers, change polarity, metadata
flags and the byte ranges used for highlighting. `Headers` also defines the
complete rows for binary, metadata-only and diagnostic files. `Byte_Model`
defines the serialized document. If a row would exceed 64 MiB, the core
returns the number of complete rows that fit and the CLI rejects the view
before printing anything.

The Git adapter supplies the message, file order, names, mode summaries,
diagnostics and contents. The proof starts from those inputs. Choosing the
right Git objects, passing the corresponding blocks to the assembler and
aligning lexer colours with the rows remain adapter responsibilities.
`git_changes` retains its documented Silver/ordinary-Ada boundary.
Filesystem access, allocation failure, document ownership, callbacks, ANSI
emission and terminal behavior are covered by integration and PTY tests.
Syntax classification has Silver safety/termination proofs. Component receipts
are not a theorem about Git, the operating system, or the terminal.

## Validation

Use matching GNAT/GPRbuild/GNATprove installations; the proof gates select the
repository's pinned GNATprove FSF release. Machine-specific choices belong in
an ignored `local.mk`.

```sh
make test              # Git fixtures, independent patch replay, ANSI and PTY
make prove-core        # this app's functional computation, a focused receipt
make prove             # core and required dependency proof gates
make flow
make format-check
```

Tests include independent patch application, read-only index/repository checks,
all supported Git endpoint combinations, separate multiline lexer states,
light/dark syntax and backgrounds, visible source escapes, Unicode search and
wide glyphs, resize/navigation, signal/normal terminal restoration, and inputs
at the 8 MiB limit with a 2 MiB process stack. The shared lexer also runs its own
native suite; Tui compares UTF-8 encoding with the independent Ada runtime over
the complete Unicode range. Mathematical ghost models are checked statically;
the exhaustive native oracles use release libraries, with focused contract
fixtures available in Tui's `test-contracts` target.

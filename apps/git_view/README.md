# git_view

A read-only project, source, diff, and history explorer. Select a snapshot,
browse its complete tree, and overlay a comparison without checking anything
out. History, tree, and source are three views of one navigation state.

```sh
./git_view                            # uncommitted work if any, else HEAD
./git_view feature                    # any commit, branch, or tag
./git_view v1.0..v2.0                 # a comparison: base..snapshot
./git_view src/parser.adb             # that file at HEAD, with its history
./git_view --base v1.0 v2.0           # the same comparison, spelled out
./git_view --worktree                 # HEAD -> working tree
./git_view --index                    # HEAD -> index
./git_view --all --author NAME        # history across refs, filtered by author
./git_view main -- src/               # directory-scoped history
```

`--since`, `--until`, `--grep`, and `--first-parent` filter history. Start from
any directory in the repository. Paths inside the explorer are repository
relative. `--no-mouse` leaves mouse handling to the terminal.

## The model

What is on screen is one state: a **snapshot** (a commit, the working tree or
the index), what it is compared against (its **base**), an open **path**, and a
**position** in that path. Each pane is a projection of it: the history
browses the revision axis, the tree the path axis, the source the position
axis. Every key changes one or two of those values, and the panes follow.

**A comparison is an overlay, not a view.** The source always shows the whole
file at the snapshot. With a base, it is decorated by the comparison: the
unified view interleaves the base's removed lines as pale red ghost rows with
the snapshot's lines, added ones on a pale green wash, and folds the unchanged
runs far from any change into one row each. Opening a fold, or all of them, is
a matter of depth rather than a different mode. Without a base the same file is
simply browsed. The base is the snapshot's first parent by default; any history
row can be marked as the base instead, which makes moving through the history a
review of everything since that commit; and clearing it browses plainly.

**The history is always the history of what you are looking at.** Entering the
source makes the history that of the open file; drawing a line range there and
committing it makes it the range's, the way `git log -L` follows lines;
entering the tree makes it the repository's again, or that of a directory
opened with Enter. The history pane keeps whatever it follows while it has the
keyboard itself, so moving through it walks the file, or the range, through
time.

**The position survives.** It is kept as a line of the file, in one revision's
numbering, and carried through every change of revision, side and fold by the
line correspondence `git_changes` computes from the comparison. Stepping to an
older revision of a file keeps the cursor on the same line of code, and the
code on the same row of the screen; flipping between base and snapshot keeps
it on the line that replaced it; a position inside a fold opens that fold.

History lists the working tree and the index above the commits when their
respective categories contain changes, and a scoped history only when those
changes touch what it follows. The tree lists the commit message as its first
row, `COMMIT_MSG`, above the files: what the commit says about itself is read
the same way as what it changed. The changed files are listed in the order they
are best reviewed in: specifications and headers first, then the code, then
tests.

At startup with no argument the snapshot is the uncommitted work when there is
some, as `git status` would report it, and `HEAD` otherwise; the base is its
first parent, the tree lists the changed files with the first of them open, and
the cursor is on its first change. A comparison with no file to open falls back
to the commit message.

The whole state -- snapshot, base, path, position, what the history follows,
filters, visibility, side, folds, focus, per-pane selections, viewports, and
search patterns -- is a single value. That is why back and forward restore a
location completely rather than approximately.

## Navigation

| Key | Action |
| --- | --- |
| Tab | Cycle history, tree, source focus; entering the tree or the source sets what the history follows |
| j/k, arrows | Move the selection, which the panes to its right follow at once, or the source cursor |
| Enter, left click | Open a commit, file, search result or fold: a directory scopes history to itself, a file takes the keyboard |
| `[` / `]` | Step to the older / newer revision in the history, keeping path and position |
| `(` / `)` | Previous/next change in the file |
| `{` / `}` | Previous/next changed file |
| v | Blink: show the base alone, then the snapshot alone |
| u | Unified: interleave both again |
| e / E | Open the fold under the cursor / open or close every fold |
| B | Blame column: who last changed each line |
| t | Trace: go to the commit that last changed the line under the cursor, on that line |
| T | Trace at the parent: the same, for the line's version before this comparison's change |
| V | Start a line range at the cursor; V again makes it what the history follows |
| Escape | Cancel the range being drawn, or stop following one |
| m | Mark the selected history row as the base |
| x | No base (plain browsing) / automatic base |
| b | Set the base by revision; empty input restores the automatic base |
| c | Select snapshot and history root by revision |
| a | Tree: changed only / all files |
| F | Widen the history back to the whole repository |
| /, n/N | Literal search in the focused pane; next/previous match |
| S | Literal search throughout the snapshot; Enter opens a result on its line |
| w / i | Working tree / index snapshot, which are also the first two history rows |
| Left drag | Select pane text; releasing copies it to the clipboard |
| Drag a pane boundary | Resize the two panes on either side of it |
| Wheel | Scroll the pane under the cursor, which also takes the keyboard |
| PageUp/PageDown, Space, Home/End | Page or jump within the focused pane |
| h/l, left/right | Horizontal scrolling |
| z | Maximize/restore; a terminal too narrow for three panes drops the most disposable one, and never the focused one |
| Backspace / Alt-Left | Back |
| Alt-Right | Forward |
| r | Refresh repository data |
| q | Quit |

Enter a prompt value and press Enter; Escape cancels.

Moving the selection is how the explorer is read: the history pane's row is
the snapshot and the tree pane's row is the path, so arriving on a row shows
it. Enter keeps the row you arrived on and moves the keyboard to the next pane.
A run of moves records one location, the one it started from, so back leaves a
browse rather than retracing it. Moving through the repository's history keeps
the open file while each commit still lists it, and opens the commit's first
changed file otherwise; moving through a file's history keeps the file.

A file's history row is the commit that last changed it: a snapshot that left
the file alone shows the version that commit made, and its row is the one
selected. Tracing follows Git's blame, renames and moves within the file
included; tracing at the parent steps over a change that only reformatted or
moved the line, which is the usual reason to trace twice. A line of the working
tree that no commit has yet cannot be traced.

A commit message reads as the commit's own account of itself: the object name,
who wrote it and when, then the message as Git stored it. It is a row like a
file, so it stays open while moving through the history; it names no path, so
the history does not narrow to it.

Commits compare with their first parent; roots compare with the empty tree.
History marks merges with `M`, and includes parent IDs and ref decorations. Selecting a historical commit does not
restrict the history list to that commit's ancestors: you can move both
backward and forward through the original history scope.

The unified view carries the snapshot's line number in a column as wide as the
file needs; a base-only row leaves it blank, since there is no snapshot line to
name:

```
   40 | unchanged line
-     | line the base had here
+  41 | line the snapshot has instead
  ... 120 unchanged lines
```

The washes change only the background, so Ada, Markdown, OCaml, Python, and
the other recognised source formats retain their token foreground colours.
Blinking to one side shows that side's exact file with its own numbering. New
and deleted files report the side on which they are absent, and their existing
side remains readable as ordinary source. Binary files and changed submodules
have placeholders. Untracked, nonignored files are available in the
working-tree view.

The back/forward stack retains 128 locations in each direction; a new
navigation discards the forward branch.

## Implementation and verification

`Git_View_Model` holds frontend-independent navigation values and transitions.
`Git_View_Explorer` derives three pager panes from those values. Both are
SPARK, with Silver verification of runtime safety. The existing proved pager,
input, search, and legacy viewer remain in use.

Panes themselves are no longer this project's code. `Tui.Panes` in the sibling
TUI crate owns the row of panes, hit-testing, gesture recognition, the
selection and its viewport coupling, the overlays and the clipboard encoder;
`Tui.Term.Clipboard` writes the OSC 52 sequence, because that is an effect and
effects live in the driver. What each frontend keeps is policy: what a click
means, which panes it declares and how disposable each is, and — now stated
rather than implied — whether the wheel moves the keyboard. It does in the
explorer and does not in the legacy viewer, which is the divergence the two
copies had before they became one.

`Behavior_Tests` pins the decisions those units make -- commit-id and
ref-decoration parsing, landmark navigation, diff-line and syntax
classification, the keymap, the pane row this frontend declares and the status
text -- from
literal inputs, with no repository, terminal or timing involved. Proof covers
safety; this suite covers intent, and is what a move of this code between
frontends or crates is checked against.

`Git_View_Repository` is a trusted repository adapter. Every Git query it
makes goes through the [`git_changes`](../../libs/git_changes) library in this
repository: change kinds, old/new paths, metadata, changed spans, snapshot
inventories and contents, snapshot search, revision resolution, history and
line-range history, blame, and the line correspondence between the two sides
of a compared file.
No Git process is started in this project, and no repository path is read
directly. Document assembly, caching, and the worker mailbox are outside
SPARK and covered by integration tests. Silver does not establish Git's
behavior or the semantic correctness of the rendered diff.

A frame names what each source row stands for: a line of the snapshot or of
the base, in that side's numbering, or a fold. The explorer keeps the position
as such a line, and the adapter finds it again in the next frame: across the
comparison when the other side is shown, and across revisions by comparing the
two for the open path. That is the only way a position moves, so stepping,
blinking, folding and tracing agree on where a line went. The correspondence
is line-based; a structural matcher would replace the spans it reads, not the
way positions are carried.

Repository requests run on a worker. Results carry a generation and obsolete
results are discarded. The terminal keeps processing input while loading, and
a request submitted while one is running replaces it rather than queueing
behind it, so holding an arrow key down costs the frames it skips nothing.

What a keystroke costs is what it changes. The repository handle, revision
resolutions, comparisons, commit contents and the history walk are each kept
under the inputs they were made with, and so are the rendered history and tree
panes: moving the scope within one comparison rebuilds the source alone, and a
snapshot listing is asked for only when something needs it -- the complete
tree, a working tree's untracked files, or a path the comparison never
mentions. A row of a pane names its commit or path as a slice of one buffer
per pane, so a frame costs the identities it carries rather than a fixed size
per row. Pressing `r` drops all of it and asks Git again.
The worker finishes an active repository query before stopping; terminal
state is restored when the UI exits.

What reaches the terminal is the same economy. A frame already loaded stays
on screen while the next one is fetched, marked `[loading]` on the status
line, so a keystroke repaints the cells it changed rather than blanking the
panes and painting them back; the selected row moves at once and the panes
that follow it catch up. Only the first load, with no frame to hold, shows a
banner. Beneath that, only cells that differ from the last frame are written,
a run of neighbouring cells costs one cursor move rather than one per cell,
and the frame is wrapped in synchronized output so a terminal that
understands it never shows one half drawn.

```sh
gprbuild -P git_view.gpr -j4
gnatprove -P git_view.gpr --level=2 -j4
gprbuild -P tests/explorer_tests.gpr -j4
obj/tests/model_tests
obj/tests/behavior_tests
obj/tests/load_bench HEAD PATH      # frame timings in the current repository
python3 tests/run_explorer_tests.py
python3 tests/run_explorer_pty_tests.py
python3 tests/run_mouse_tests.py        # legacy regression suite
```

Use one matching GNAT/GNATprove toolchain for the application and dependencies.
The project uses Ada 2022. Alire pins the TUI libraries and git_changes by
path within this repository.
`-XMODE=debug` builds the TUI without optimization; release is the default.

Code intelligence at a revision (go-to-definition, references), structural
diff and moves, review annotations, combined merge views, and side-by-side
rendering remain deferred; [ROADMAP.md](docs/ROADMAP.md) records what is next. History is loaded in full, within the capture limit; files
and command captures are limited to 64 MiB and path identities to 4096 bytes.
Unborn repositories are not yet supported. Repository search is the
library's fixed-string snapshot search over tracked files; untracked files
can be opened and searched individually.

The original two-pane diff viewer is available with `--legacy`; see
[LEGACY.md](docs/LEGACY.md) for its syntax highlighting and its own key bindings.
Both frontends now share one pane layer — layout, hit-testing, gesture
recognition, selection and clipboard encoding all live in `Tui.Panes` — so
mouse selection, clipboard copy and pane resizing behave the same in each.

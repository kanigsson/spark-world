# git_view roadmap

Completed entries are deleted from this file rather than kept with a
"done" marker, so everything here is work that remains. What was built
and why is recorded in the commit history and, where it is user-visible,
in the README.

The direction is one navigation state -- snapshot, base, path, position --
that every pane projects, with a comparison as an overlay on the source
rather than a view of its own, a history that is always the history of what
is being looked at, and a position carried from revision to revision by a
line correspondence. That model is in place; the entries below build on it.

## Following a file across renames

Status: proposed. Gap in the model.

Two of the three ways a position travels already follow a rename: blame,
which tracing uses, and `git log -L`, which a range history uses. The third
does not. A file's history is walked with a plain pathspec, so it stops at
the commit that gave the file its name, and carrying a position between two
revisions compares them for the one path, without rename detection, so a
file that had another name in the older revision arrives as an added file
and the position lands near its top.

Both belong below the app. The history query needs a follow option
(`--follow` is limited to one path and a linear walk, which is exactly the
file-history case), and carrying a position needs a comparison restricted
to a path that still detects the rename, which a pathspec on the new name
alone does not give. With both, the frame can name the path the file had in
the revision being shown, and the tree can select it.

## Code intelligence at a revision

Status: proposed. The largest open piece of the direction.

Go-to-definition and references are jumps along the path and position axes
at a fixed revision, so the navigation state already has room for them: a
jump is a new path and position pushed on the stack like any other. What is
missing is an answer to "where is this defined" at a revision that is not
checked out, and in which of the two worlds the question is asked. The
second is settled: the row under the cursor names its side, so a deleted
line asks in the base and an added one in the snapshot.

For the first, approximate resolution comes first, behind an interface that
a precise backend can implement later: an identifier's declarations found
by a syntactic scan of the snapshot, which the snapshot search already
comes close to. A language server needs a checked-out tree and a coherent
project environment that old revisions may not provide; a precomputed
index per commit needs infrastructure. Either can come later behind the
same interface.

## A structural correspondence

Status: proposed.

The line correspondence is the one primitive that decoration, stepping,
blinking, tracing and range history consume. It is computed from Git's line
spans. A structural matcher (GumTree-style, over a syntax tree) would
implement the same interface and improve all of them at once: a moved block
keeps its history, and a position survives a reformatting. The one new
presentation need it brings is moves: linked highlights between a source
and its destination, which the per-row marks cannot express and which want
the intra-line spans below first.

## Diff presentation

Status: proposed. Partly defect, partly enhancement.

**The pale washes assume a light terminal.** The theme's own rationale is
that the scheme is written against the sixteen-entry base palette precisely
so that colours follow the user's terminal theme instead of imposing one --
and then the added and removed row backgrounds are hardcoded near-white
pastels. On a dark terminal they read as near-white blocks rather than as a
tint. They need either a light and a dark variant selected from the
terminal's background, or to be expressed as a blend against it, or to fall
back to the base palette.

**Intra-line difference.** Highlighting the changed span within a modified
line rather than the whole row is the single largest readability gain
available in the unified view. The per-row mark carries one value per line;
it needs a column range per mark, which is a change to the repository
worker's output rather than to the painter alone.

**Side-by-side when the terminal is wide.** The unified view is the default
and stays so; a wide terminal can show the base and the snapshot next to each
other, row-aligned by the correspondence. The row table already names both
sides' lines, which is what the alignment needs.

**Fold depth.** A fold opens completely or not at all. Revealing a few lines
at either edge of a fold, as review tools do, would make the common case --
"what is just above this hunk" -- one key rather than a whole unfolded run.

**Syntax colouring toggle.** The source is coloured by language, detected
from the path. The legacy viewer's toggle for it was never carried over.

## The tree pane as a working set

Status: proposed.

The middle pane toggles between two visibilities: the changed files of the
comparison, which is the default, and the complete tree. They answer two
different questions: "what is in this comparison?" and "what else does this
repository contain?".

The pane's real subject is the set of files the reader currently cares
about. That set is seeded by the comparison but must not be limited to it,
because a central product goal is inspecting unchanged definitions,
callers, and tests without leaving the review. The proposed default
contents are therefore the changed files of the active comparison, and the
files recently opened by search, by a trace or by a jump, transient and
capped. They form a group visually separated from the changed set, so the
boundary between the comparison and material dragged in by hand stays
legible. Rows stay grouped under their directories rather than flattening to
full paths, because directory rows are how history is scoped to a subtree.

The complete tree remains available, but as an explicit browse action. Search
becomes the ordinary way to reach an arbitrary file: in-pane search should
match every path in the snapshot regardless of the active filter, and opening
a result adds that file to the working set.

Review order is by kind today: interfaces, then bodies, then tests. A
dependency order -- a unit before its clients -- is the natural refinement,
and is a question for the code-intelligence backend above.

## Navigation state as a value outside the process

Status: proposed.

The state is a single value, which is what makes back and forward exact. It
is not yet one that leaves the process: it cannot be written out, passed on
the command line, or handed to a reviewer. A textual form -- snapshot, base,
path, position, what the history follows -- would make a location
shareable and let an editor open the explorer at the line it is on.

The same entry covers the explicit tip for "the future": moving to a newer
revision is only defined relative to the history's start, which is the
current branch by default. That start is part of the state already, but
merges make "newer" ambiguous along anything but a first-parent line, and
the state should say which line it follows.

## History at scale

Status: proposed.

History is loaded in full within the capture limit, and a scoped history is
walked again for every change of what it follows. Paginated loading, and
cancellation of an active repository query when a newer request supersedes
it, are what a large repository needs. A lane graph for the history pane
belongs with the structured commit records below.

## The legacy frontend

The entries in this section describe the original two-pane viewer, which is
still available as `--legacy`.

Two structural facts ordered everything here, both analysed in
`~/aireports/2026-09-10-tui-panes-extraction.md`: the pane, mouse and
clipboard machinery existed twice in incompatible forms, and the two
frontends have separate backends of which the explorer's is a strict
superset. The first is resolved: `Tui.Panes` owns layout, hit-testing with
pane-local coordinates, gesture recognition under a declared policy, the
selection and its viewport coupling, the overlays and the clipboard encoder,
and both frontends use it. The backend half remains, as a blocking sequence
in which each step unblocks the next.

1. **Structured commit records and a narrowed backend query key.** The
   legacy commit list is formatted text whose first token must be a commit
   ID; the explorer's history rows already carry their identity separately.
   The records should hold full and abbreviated IDs, parents, author, date,
   subject, decorations, whether the row is selectable, and optional graph
   columns. Separately, the whole view state is the repository request
   today, including focus and viewport fields that cannot affect the
   answer; splitting it into the part that determines what the repository
   is asked and the part that determines only how it is drawn is what a
   cache key and a cancellation both want.

2. **Backend unification.** The legacy frontend moves onto the explorer's
   repository worker through its existing synchronous entry point, which
   avoids converting it to the asynchronous protocol at the same time. Needs
   one addition: an optional patch document in the frame, since the
   explorer replaced patches with annotated source and the legacy diff pane,
   its landmark navigation and its colouring all read patch text directly.

3. **Retire the legacy frontend.** With the pane layer and one backend in
   place it is a layout preset -- two panes and a presentation -- not a
   second program, and the `--legacy` flag goes away.

What the legacy roadmap asked for beyond that becomes explorer work with one
implementation each: a help overlay (F1) and copy actions (the commit ID,
the file name, the patch); jumping directly to a line or a commit;
bookmarks; interactive history filters (author, date, message, pickaxe
searches with `-S` or `-G`) with a visible summary of the active ones;
merge-aware comparisons -- cycling through parents, a combined diff, the
merge base -- with a `parent 1/2` indicator; and per-view comparison
controls: context size, whitespace, word diff. Those settings are part of
the repository request and must be part of its cache key. Mutating
operations such as checkout or reset stay outside, or behind an explicit
confirmation layer.

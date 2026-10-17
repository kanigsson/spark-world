The individual features aren't the hard part, and I think the presentation problem mostly goes away once you pick the right underlying model. Here's how I'd approach it.

## One state, many projections

Everything you listed is a slice of one space: **revision × path × position-in-file**.

- A diff is two points on the revision axis, restricted to the paths that differ.
- File history is the revision axis at a fixed path.
- Line-range history (`git log -L`) is the revision axis at a fixed path and range.
- The file tree is the path axis at a fixed revision.
- Go-to-definition is a jump along the path/position axes at a fixed revision.

So I wouldn't design "views" and then a way to switch between them. I'd design a single navigation state, and derive every pane from it:

```
state = {
  head:     revision        # the "world" you're looking at
  base:     revision | none # if set, everything is shown as a diff against it
  path:     file | dir
  position: line/range/symbol
  side:     head | base     # which world the cursor lives in
}
```

Every user action changes one or two fields. Switching views then just means choosing which axis you're browsing. That state should also be serializable, like a URL, and pushed onto a browser-style back/forward stack. Without that, deep navigation across time and definitions becomes disorienting fast.

The most important consequence: **a diff is an overlay, not a view.** When `base` is set, the file view shows the full file at `head` with diff decorations. Unchanged regions are folded by default and can be expanded without limit. "Show only changed portions" and "navigate the full file" become two fold levels of the same thing, not two modes. Magit's section folding is good prior art for how this feels.

## A layout that follows the state

Three panes, each a projection of the state:

1. **Navigator (path axis).** The tree at `head`, decorated by the diff against `base` if one is set.
2. **Content (position axis).** The file at `head`, with overlays for diff, blame, or references.
3. **Timeline (revision axis).** Its scope follows focus: repo history when the focus is on the tree root, file history when it's in a file, range history when you have a selection. "The timeline is always the history of what you're looking at" is a rule users learn once.

Selecting a single commit on the timeline sets `(base, head) = (commit^, commit)`. Selecting a range sets both endpoints. Clearing `base` drops you into plain browsing of that revision. Those three gestures are the whole "switch between diff and browse" story.

## Your specific questions

**Default view.** Let the entry point decide the initial state, since the view is always the same:

- `tool A..B` or `tool <commit>` opens with base and head set.
- `tool <file>` opens that file at HEAD with the file timeline focused.
- A bare `tool` behaves like `git status`: it shows working tree vs HEAD if dirty, otherwise the last commit.

**Which files to show.** Show the full tree at `head`, with a filter toggle for changed files only. That filter is on by default when you enter via a diff, but widening it should cost one keystroke.

This matters because the classic failure of PR review UIs (GitHub, GitLab) is that the file you most need is often *unchanged*: the caller of the modified function, the spec whose contract the body must satisfy. Deleted files should appear as ghost entries, and renames should be shown as moves rather than a delete plus an add.

The order of changed files is also worth thinking about. Alphabetical is rarely the right review order. For Ada, specs before bodies before tests is an obvious default, and a dependency order is a natural later refinement.

**Before/after.** Unified inline is a good default, with side-by-side when the window is wide. Also provide a key that flips the whole file between pure-base and pure-head. This blink comparison is underrated for spotting what actually changed in dense code.

The `side` field matters more than it looks. Once you add go-to-definition, the tool must know which world you're asking in:

- On a deleted line, you're in `base`.
- On an added line, you're in `head`.
- On a context line, both are valid, and you map the position across.

**Evolution over time.** It is relevant, and I'd offer three things:

- **Stepping with position preserved.** `[` and `]` move to the previous or next revision touching the current file or range, keeping the cursor on the corresponding line. This is what makes time travel usable rather than a way to get lost. Perforce's Time-lapse View is the closest prior art.
- **Range timeline.** The `git log -L` output as a scrollable list of small diffs of just that region. For "how did this function get this way," it beats any slider.
- **Blame-walk.** Jump from a line to the commit that introduced it, which puts you in that commit's diff. Then "reblame at parent" skips formatting or rename commits. Fugitive and tig do this, and it's the most natural way to navigate the past.

For the "future" direction, note that git has no child pointers, so "next" is only defined relative to a reference tip. Make that tip explicit in the state (defaulting to the current branch, first-parent line), otherwise merges make "the future" ambiguous.

## The abstraction to get right early

Diff rendering, position preservation across revisions, blame, and range history all consume the same primitive: **a correspondence between two revisions of a file**, answering "where did this position go?" Make that a pluggable interface:

- Version 1 implements it with line diffs plus git's rename detection.
- Later, a GumTree-style AST matcher implements the same interface.

With that interface in place, semantic diff doesn't just improve rendering. It also improves time-travel stability, blame accuracy (a moved block keeps its history), and range tracking, with little UI change. The one genuinely new presentation need semantic diff brings is **moves**. They need linked highlights between source and destination, which a line diff can't express. That's worth anticipating in the frontend choice.

## Code intelligence on historical revisions

This is the hardest technical piece, and it constrains the other decisions. LSP servers index the working tree on disk, so go-to-definition at an arbitrary past revision doesn't come for free. Your options:

- **Temporary worktree per revision, with a real language server.** Accurate, but slow and heavy. The Ada Language Server needs a project file and a coherent environment, which old revisions may not provide.
- **Precomputed per-commit indices (SCIP/LSIF, as Sourcegraph does).** Fast to query, but it requires indexing infrastructure.
- **Tree-sitter-based approximate resolution (e.g., GitHub's stack-graphs approach).** Cheap and revision-agnostic, but imprecise for overloading-heavy languages like Ada.

A reasonable path is approximate resolution first, with the precise backend used when available, both behind one interface.

## GUI vs TUI, plugin vs standalone

I'd separate a **headless engine** from the frontend. The engine owns the revision model, correspondences, diff backends, and index cache, driven through a gitoxide or libgit2 layer. That keeps the frontend decision reversible and makes an editor plugin a later frontend rather than a rewrite.

On the frontend itself:

- **Editor plugin.** You get familiar navigation and working-tree LSP. But editors are built around "a file on disk at the current checkout," and you'd fight that model constantly for historical states. VS Code webviews escape it, but then you lose most of the editor integration you came for.
- **TUI.** Fits git users and ssh, and difftastic proves structural diffs can render well in a terminal. It gets cramped for side-by-side on narrow terminals, and for move visualization and hover-heavy code intelligence.
- **Local web GUI** (a local process serving a browser UI). Richest rendering, easiest place to experiment with semantic-diff presentation, cross-platform.

Since your stated difficulty is the interaction model, I'd prototype in whichever frontend lets you iterate fastest on it. For me that's a TUI (Textual or ratatui) if the target users live in terminals, and a local web UI if semantic diff is central to the vision. Either way, design the state model first. If "diff = browse with a base set" and "timeline follows focus" feel right in a rough prototype, most of your open questions will have answered themselves.

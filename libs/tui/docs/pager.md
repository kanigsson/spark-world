# Tui.Pager

The embeddable pager **engine** — the heart of the ecosystem. Written in SPARK
and proved free of run-time errors. See **Proof status** for what is and isn't
proved.

It is the layer that combines the foundations: the line index, the display
widths and the cell surface all meet here.

## What it is

A pager as a **component**, not a program: it owns no terminal and runs no loop.
A host gives it materialised content and a surface to draw on; the host owns the
screen and the event loop. The standalone pager and a git viewer will be two
such hosts.

- `Tui.Pager` — shared types (line numbering reused from `Tui.Text`, screen
  `Dimension`, tab width).
- `Tui.Pager.View` — the **viewport**: `Top`/`Left`/`Height`/`Width`, with
  `Scroll_*`, `Page_*`, `Half_Page_*`, `Go_Top`/`Go_Bottom`, `Set_Size`. Every
  operation keeps the view within the content — you cannot scroll past either
  end.
- `Tui.Pager.Render` — `Draw`: paint the visible content into a `Tui.Surface`.
  Decodes UTF-8, uses `Tui.Width` for column advance (wide glyphs take two cells,
  combining marks none), expands tabs, applies horizontal scroll, truncates at
  the surface width, and blanks rows past end-of-content.

```ada
V : Tui.Pager.View.Viewport;
...
Tui.Pager.View.Set_Size (V, Height => Rows, Width => Cols, Total => Lines);
Tui.Pager.View.Scroll_Down (V, Lines, 1);
Tui.Pager.Render.Draw (Target_Surface, Content_Buffer, Line_Index, V);
```

## Key design decision: materialised content, not a Source interface

The engine consumes **already-materialised content** — a `Tui.Text` line index
over a byte buffer the host holds — rather than an abstract `Source` interface
that the engine would call back into. That is deliberate: a `Source` (a file read
on demand, `git log` output) is the **I/O boundary**, inherently non-SPARK, and
belongs in a host or a thin adapter — not inside the proven core. Keeping content
as plain data is what lets the entire engine be pure and provable, and what lets
the tests validate it with no terminal present.

## What's here vs. deferred

Built and proved now: the viewport (`View`) and rendering (`Render`).

Deferred to the host / a later layer (the orchestration + I/O boundary):

- an abstract **Source** interface for lazily-generated content;
- the **Engine** instance with a key-command map and host callbacks (Enter
  opens a commit, "selected line N", etc.).

## Search

`Find_Next` and `Find_Prev` look for the installed literal pattern and pin the
matching line to the top of the pane, except on the last page, which cannot
scroll that far: there the match stays below the top. `Last_Hit` names the
matching line itself, for a host that marks it or puts a cursor on it, and a
repeated search continues from that line rather than from the top, so the same
match is not found twice. Both hold only while the match is still on screen;
any other command, `Go_To_Line` and `Set_Pattern` forget it.

## v1 layout simplifications (documented, revisitable)

- long lines are **truncated**, not wrapped (wrap is a future layout mode);
- control characters other than TAB, and combining/zero-width marks, are not
  drawn (they advance nothing) rather than shown in caret notation;
- a wide glyph straddling the left scroll edge is skipped; one straddling the
  right edge keeps its head cell.

## Proof status

`View` proves the exact clamped result of every scrolling, paging and resize
operation, with frame conditions for unchanged fields. `Search.Find` proves
literal membership, the nearest matching line in the chosen direction, and
absence of matches on failure.

`Layout.Pixel` independently specifies one source display column. It decodes
strict UTF-8, expands tabs to the next requested stop, skips controls and
combining marks, and leaves wide-glyph continuation cells blank. `Render.Draw`
proves that **every surface cell** equals this model at the requested vertical
and horizontal offsets. Rows after EOF are blank, all cells have default
styles, and the proof includes zero-sized surfaces and empty lines. It uses the
surface dimensions; the viewport Height and Width are intentionally ignored.

The model shares the decoder and width lookup, whose own functional contracts
are proved separately. Width classification is relative to the shipped tables,
not a claim that those curated tables cover every current Unicode character.
Actual terminal output remains in the terminal adapter. Engine orchestration
retains its documented safety/invariant scope; callers can use View, Search
and Render directly when they need their stronger functional contracts.

`make prove` checks all library units and fails on any outstanding check.
The native tests include an independent ASCII/tab expansion oracle and explicit
UTF-8, wide-glyph, clipping and trailing-row cases.

## Where this lives

```
src/tui-pager.ads
src/tui-pager-view.ads
src/tui-pager-view.adb
src/tui-pager-render.ads
src/tui-pager-render.adb
src/tui-pager-engine.ads
src/tui-pager-engine.adb
src/tui-pager-search.ads
src/tui-pager-search.adb
tests/src/test_pager.adb
demo/src/demo_pager.adb
```

The whole library builds, tests and proves as one; see the crate
[README](../README.md) for the commands. To prove this layer alone:

```sh
gnatprove -P tui.gpr -u tui-pager.ads
```

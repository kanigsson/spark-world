# Tui.Surface

An in-memory grid of styled terminal cells, plus a minimal frame **diff**,
written in SPARK with functional contracts. See **Proof status** for the exact
scope.

## What it is

- `Tui.Surface` — a `Surface (Rows, Cols)`: a 2-D grid of `Cell`s, where a cell
  is a glyph plus foreground/background `Color` and a `Style`. Bounds-safe
  `Get` / `Set` / `Blank` / `Clear`, each carrying a full frame condition
  ("everything else is unchanged"), and `Copy` — a region blit of one whole
  surface into a rectangle of another, the compositing primitive a multi-pane
  host uses to assemble per-pane surfaces into the screen.
- `Tui.Surface.Diff` — `Compute (Previous, Current, Changes, Count)`: the set of
  cells that changed between two frames, so a driver repaints only those.

Rendering here is **data, not effect**: a producer fills a surface, a driver
reads it. The library performs no I/O and touches no terminal.

## The conventions this layer sets

1. **One namespace.** Everything lives under `Tui.*`. The root `Tui` is `Pure`
   and empty so it never constrains a child.
2. **The library is SPARK and only SPARK.** Every unit in `src/` is
   `SPARK_Mode => On` and proved free of run-time errors. No syscalls, no I/O,
   no global state.
3. **Anything that touches the OS lives outside the library crate.** The only
   terminal-aware code is the throwaway `demo/`, kept out of `tui.gpr`
   precisely so a consumer never drags I/O in. The driver is its own crate,
   `tui_term`, `SPARK_Mode => Off` at its edges — the one boundary in the
   ecosystem that is about trust rather than size.
4. **Contracts and independent tests.** Proof covers the stated properties for
   all admissible inputs; native examples and exhaustive small-frame tests
   check concrete expectations.

## Proof status

`Set`, `Blank`, `Clear` and `Copy` prove their results and complete frame
conditions. `Diff.Compute` proves an exact minimal change set: every reported
cell differs and carries its new value, every differing cell is present, and
the results are strictly ordered by row and column. Strict ordering implies
uniqueness. Its loop invariants track soundness, order and coverage through
the visited prefix of the grid, including empty dimensions.

The functional properties are postconditions checked by GNATprove FSF 16;
`Is_Complete` is part of `Compute`'s contract. Native tests independently scan
all pairs of six-cell binary frames and compare the full ordered change list.
Actual terminal display remains a driver concern.

## Where this lives

```
src/tui-surface.ads
src/tui-surface.adb
src/tui-surface-diff.ads
src/tui-surface-diff.adb
tests/src/test_surface.adb
demo/src/demo_surface.adb
```

The whole library builds, tests and proves as one; see the crate
[README](../README.md) for the commands. To prove this layer alone:

```sh
gnatprove -P tui.gpr -u tui-surface.adb
```

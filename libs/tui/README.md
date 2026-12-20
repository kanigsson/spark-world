# tui

The proved half of a small terminal-UI ecosystem: everything that can be
computed without touching a terminal. Display widths, a line index over a byte
buffer, a grid of styled cells and its frame diff, a key decoder, the pager
engine, and the app kit that hosts of the engine share. All SPARK, all proved
free of run-time errors, no I/O and no OS anywhere in it.

The terminal itself lives in `tui_term`, the other half of the ecosystem in
this repository. That split is the one boundary in it, and it is about trust
rather than size: `tui_term` keeps termios, signals and controlled types outside SPARK, so keeping it separate is what makes "this
library performs no I/O" a structural fact instead of a convention — and keeps
syscalls out of the build closure of everyone who only needs the proved parts.

## The layers

| Package | What it does | Notes |
|---|---|---|
| `Tui` | the empty `Pure` root | a compilation unit so children can exist |
| `Tui.UTF8` | code-point decoding | shared by the width, input and render paths |
| [`Tui.Width`](docs/width.md) | display columns for a code point | the `wcwidth` Ada lacks |
| [`Tui.Text`](docs/text.md) | line index over an immutable buffer | offsets, not copies |
| [`Tui.Surface`](docs/surface.md) | grid of styled cells, plus frame diff | rendering as data, not effect |
| [`Tui.Input`](docs/input.md) | terminal byte stream to key events | interprets bytes; never reads them |
| [`Tui.Pager`](docs/pager.md) | the viewport engine: view, search, render | the heart of the ecosystem |
| [`Tui.App_Kit`](docs/app_kit.md) | search-pattern editor, status-line buffer | what every host needed twice |
| [`Tui.Panes`](docs/panes.md) | a row of panes: layout, hit-testing, gestures, selection, clipboard encoding | one engine paints one surface; this composes several |

Width uses [Array_Search](../../libs/array_search/README.md) for interval
lookup. Clipboard encoding uses [Ore](../../libs/ore/README.md) for Base64.

The dependency order is width, text, surface and input over the root, then the
pager over those, then the app kit and the pane layer. It is a shallow DAG and
stays one.

## Why one crate

These were eight crates — a root, six layers and the driver — and the split
bought nothing measurable. The package hierarchy is the API and it is
independent of packaging: `Tui.Width.Char_Width` is spelled the same either
way. No consumer ever took a subset; both hosts `with`ed the identical set.
Meanwhile the root crate existed only as an artifact of the split, since
someone has to own the empty `Tui` as a compilation unit and per-crate copies
collide the moment two of them share a build closure.

What the split did cost was standing: eight manifests, project files, READMEs,
object and library trees, and a path-pin block in every consumer. Merging
retires all of it and deletes the root crate outright. A static library links
only referenced objects, so nothing grows.

The one thing worth watching was proof scoping: each crate used to prove in
isolation, which kept runs fast and failures attributable. One `Prove` package
at level 2 covers the merged library. `make prove` uses the
[pinned FSF release](../../tools/toolchain.mk) with CVC5, Z3 and Alt-Ergo.
Use `-u` for a focused run.

## Build, test and prove

```sh
gprbuild -P tui.gpr                          # the library
gprbuild -P tests/tests.gpr                  # the behavioural suites
(cd tests && for t in test_width test_text test_surface test_input \
                     test_engine test_pager test_app_kit test_panes; do ./$t; done)
gprbuild -P demo/demo.gpr                    # the throwaway demos
make prove                                  # includes the bounds instance
../../tools/gnatprove --fsf -P tui.gpr -u tui-width.adb  # ... or one unit at a time
```

`-XMODE=debug` builds without optimisation and keeps `-gnata`, so the contracts
run as assertions; release is the default, since the contracts are proved
statically and need not run.

## Layout

```
alire.toml     crate manifest and path pins for array_search and ore
tui.gpr        library project + gnatprove switches
src/           the layers above, all SPARK_Mode => On
tests/         behavioural suites, one per layer, ordinary Ada with -gnata
demo/          throwaway programs, one per layer, NOT SPARK
docs/          per-layer documentation: what each is, and what its proofs cover
```

## What proof does and does not say

The byte-to-pager path has functional contracts: strict UTF-8 encoding/decoding, membership
in the shipped width tables, exact line partitioning, exact viewport motion,
nearest literal matches, exact keyboard decoder transitions, complete unique
frame differences, and every rendered surface cell. `Pager.Layout.Pixel`
is a one-column observation model; `Pager.Render.Draw` proves that the complete
surface agrees with it, including tabs, clipping, wide-glyph continuation blanks
and blank rows after EOF. Styling is a later operation.

These are software-policy guarantees. Width-table completeness against Unicode,
actual terminal behavior and OS I/O are outside them. Other TUI layers retain
their documented safety and invariant contracts; the pager proof does not turn
every app-kit or pane operation into a functional theorem. The per-layer docs
state the precise scope, and `make prove` rejects any outstanding check.

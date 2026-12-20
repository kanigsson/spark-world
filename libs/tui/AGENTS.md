# tui

The proved, I/O-free half of the terminal-UI ecosystem: display widths, a line
index over a byte buffer, a grid of styled cells and its frame diff, a key
decoder, the pager engine, the app kit and the pane layer. All SPARK, no I/O,
no OS.

## The one rule

**Nothing in `src/` may touch the terminal, the OS, or `Ada.Text_IO`.** The
sources have no context clauses onto anything of the sort, and that is the
property the whole split exists to keep: `tui_term` keeps its OS/session adapters outside SPARK
so that this library can be entirely on. A syscall added here is not
a small compromise; it moves the boundary and puts termios into the build
closure of everyone who only wanted the proved parts.

Rendering is data, not effect: a pane produces a surface, and someone else
writes it out.

## One crate, on purpose

This was eight crates — a root, six layers and the driver — and was merged into
one. The package hierarchy is the API and is independent of packaging;
`Tui.Width.Char_Width` is spelled the same either way, no consumer ever took a
subset, and a static library links only referenced objects. Do not split it
back up without a consumer that actually wants a subset. The README records the
reasoning in full.

The layer order — width, text, surface and input over the root, then the pager,
then the app kit and panes — is a shallow DAG. Keep it one.

The width tables instantiate Array_Search.Bounds. The clipboard uses
Ore.Base64 for a single quartet. Both libraries have their own proof
targets, so the TUI proof checks this project with `--no-subprojects`.

## Build, test, prove

```sh
gprbuild  -P tui.gpr                       # release by default
gprbuild  -P tui.gpr -XMODE=debug          # -O0, -gnata: contracts run
gprbuild  -P tests/tests.gpr && (cd tests && for t in test_width test_text \
   test_surface test_input test_engine test_pager test_app_kit test_panes; \
   do ./$t; done)
../../tools/gnatprove -P tui.gpr --no-subprojects --level=2 -j8   # 1090 checks, all proved
../../tools/gnatprove -P tui.gpr -u tui-width.adb  # one unit, seconds
```

Object and library directories include the build mode. Keep them separate:
otherwise timestamp-only client builds can reuse an assertion-enabled archive
for a release executable, making recursive ghost models execute at runtime.

`demo/` is throwaway, one program per layer, and is **not** SPARK. It exists to
look at a layer by hand; it is not a test and nothing depends on it.

## `Byte` and `Code_Point` are the root's

`Tui.Width`, `Tui.Text` and `Tui.Input` each used to declare their own `Byte` /
`Code_Point`. Those were distinct *types*, so a byte read by `Tui.Input` and a
byte held by `Tui.Text` needed a conversion between them. There is now one
declaration in `Tui`, and the layers carry subtypes of it under the same names
so that `Tui.Text.Byte` still resolves for clients that spell it that way.

Two consequences worth knowing before changing it back. A name inherited from
a parent is not a declaration in the child, so the subtypes cannot simply be
deleted — every qualified client reference would stop compiling. And the
operators now belong to `Tui`, so `use Tui.Text;` alone no longer makes `=` on
`Byte` directly visible; a unit that needs it says `use type Tui.Byte;`.

`Tui.Text` also owns the `String` <-> `Buffer` conversion now (`To_Buffer`,
`To_String`), which six tests and demos had each written. A library whose whole
input is a `Buffer` should say how to build one.

## Functional proof boundaries

`UTF8.Encode` proves strict encoder/decoder roundtrip, replacing surrogates
and out-of-range wide characters. Keep it shared with the terminal driver;
the native Unicode sweep compares an independent runtime implementation.
`UTF8.Decode` proves both the decoded scalar and byte length against the strict
sequence classifier, including the replacement policy. `Width` proves binary
search membership in the shipped interval tables. Table completeness against
Unicode is outside this claim; keep their documented provenance and scope.

`Text.Build` proves exact line partitioning (including CRLF, EOF and explicit
truncation). Preserve the conditional incremental contracts of `Scan` and
`Seal`: an offsets-only index cannot detect mutation of previously scanned
bytes. `Pager.View` states exact motion and frame conditions; `Pager.Search`
states literal membership and the nearest match in either direction.

`Pager.Render.Draw` proves equality of every output cell with the independent
column-observation model in `Pager.Layout.Pixel`. Preserve `Column_State` and
the scalar step lemma: exposing the full recursive equation beneath a nested
surface quantifier makes the provers exhaust memory. These are proved lemmas,
not assumptions. Layout still follows the documented policy of skipping
controls/combining marks and keeping a wide head at the right clipping edge.

`Input.Feed` proves the complete declarative state transition `Follows`;
`Flush` proves exact reset/event behavior. Keep strict scalar validation:
overlong UTF-8, surrogates and values above U+10FFFF must not become keys.
`Surface.Diff.Compute` proves soundness, complete coverage and strict row-major
ordering (hence uniqueness). Preserve all three when optimizing frame diffs.

The remaining app-kit/pane contracts retain their documented scope; a complete
pager proof does not upgrade those APIs. Actual terminal behavior and Unicode
table completeness remain external to the theorem. Keep native differential
and edge-case tests alongside the contracts.

## Clients

`tui_term` withs `../../libs/tui/tui.gpr` and drives the terminal; `git_view`
withs both and embeds the pager engine twice. Both are in this repository, so a
change here that breaks them is fixed in the same commit.

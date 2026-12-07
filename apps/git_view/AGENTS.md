# git_view

A read-only project, source, diff and history explorer: a TUI over a git
repository. The proof-of-ecosystem app for the TUI libraries — the explorer
embeds the proved `Tui.Pager` engine three times, as history, tree and source
panes composited into one surface; the legacy viewer (`--legacy`) embeds it
twice.

## Dependencies

Shared projects in this repository:

- `../../libs/tui` — the proved, I/O-free half: surfaces, panes, the pager
  engine.
- `../../libs/tui_term` — the terminal driver, the one place syscalls are
  allowed.
- `../../libs/source_syntax` — shared syntax policy, with `Git_View_Syntax`
  retained as a compatibility name.
- `../../libs/git_changes` — every repository query; this app issues no git
  commands itself.

It exercises the shared terminal and syntax libraries, so keep its native and
PTY fixtures passing when changing those interfaces.

Don't work around bugs or shortcomings of those libraries here. Fix them
directly in the library and report it. They are in this repository, so the fix
and its client change in one commit.

The term-side split matters in both directions: this app drives `Mode`,
`Output`, `Input` and `Signals` itself rather than using `tui_term`'s
`Event_Loop`. Anything computable belongs in `tui`, above the driver.

## Build, test, prove

```sh
make build   # builds the three libraries along with the app
make test    # model and behavior suites, fixture, PTY and mouse suites
make flow
make prove
```

`-XMODE=debug` builds without optimization and keeps contracts; release is the
default. The proof level and switches live in the `Prove` package in
`git_view.gpr`, not on the command line, so `make prove` passes neither.

The test suites split by what they need: `model_tests` and `behavior_tests` are
in-process, `run_explorer_tests.py` builds fixture repositories, and
`run_explorer_pty_tests.py` drives a real pseudo-terminal.
`run_mouse_tests.py` is a legacy regression suite kept for its coverage.
`explorer_probe` loads one frame for a state given as `KEY=VALUE` arguments
and prints the frame's fields, including what each source row stands for;
that is how the fixture suite pins positions without a terminal.

## Positions are lines, not rows

The explorer keeps the cursor as a line of the open file in one revision's
numbering (`Cursor_Origin`, `Cursor_Line`), never as a row of the source
pane. The frame's row table says which line each row is, and the repository
adapter finds the requested line again when it renders the next frame —
across the comparison when the other side is shown, across revisions by
comparing the two for the open path. Anything new that moves the reader
(a jump, a new presentation) should go through that path rather than set
a row: rows change meaning with every fold, side and revision.

What the history pane follows is derived, not stored: `Timeline` and
`Has_Range` compute it from the pane entered last. Changing it means
changing the model's rule, not adding a field the explorer keeps in sync.

## SPARK posture

The app logic — state, keymap, selection rules, SHA parsing, formatters — is
proved SPARK and proves clean. `make prove` reports 3,114 checks, of which
39 are unproved, all in `git_changes`' `Core.Hunks` and `Core.Raw` parsers:
this project's level-2 run with the default provers does not close them, and
that library's own `scripts/prove.sh`, with `--prover=all`, does. Only the OS edges
are `SPARK_Mode => Off`: the main unit and the repository adapters. The git
interaction is not this project's code at all; it is `git_changes`, which keeps
its CLI interaction and owned containers outside its own SPARK core.

## `docs/`

`ROADMAP.md` is the current direction. `LEGACY.md` and
`temporal_code_explorer_design.md` describe an older direction that was not
taken; they are kept as documents, not as code, and nothing builds from them.
Read them as history rather than as specification.

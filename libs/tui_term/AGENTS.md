# tui_term

The terminal driver for the TUI ecosystem: raw and alternate-screen mode, a
`Tui.Surface` turned into ANSI/SGR bytes, keystrokes read back through the
proved `Tui.Input` decoder, resize and quit signals, and an optional event
loop. Six child packages under `Tui.Term`, plus `Tui.Term.Sys` for the raw
bindings.

## Proof boundary

Session setup, signals, callbacks and OS bindings are deliberately outside
SPARK. `Tui.Term.Output` is SPARK and proves safety, buffer bounds and termination
against the syscall shim. `make prove` checks that unit with the pinned prover;
this is not a functional theorem about terminal behavior or successful writes.
`make test` checks exact emitted bytes without a terminal. Pure reusable
algorithms belong above this boundary in `tui`. UTF-8 encoding is shared with
`Tui.UTF8` and has its own full functional contract. Use the after-image
`Output.Apply` overload for wide frames; it prevents continuation writes from
erasing unchanged heads.

## Guaranteed restore is the load-bearing property

`Tui.Term.Mode.Session` enters raw/alt mode in `Initialize` and restores in
`Finalize`, so every path that unwinds the stack — normal exit, unhandled
exception, a caught `SIGTERM` that breaks the loop — hands the terminal back.
A change that restores the terminal from an explicit call instead, or that
adds an exit path around the session object, breaks the one promise this
library makes that a user notices when it fails. Raw mode also means Ctrl-C
arrives as a key rather than a signal, so the host, not the runtime, decides
what it does.

## Build and test

```sh
gprbuild -P tui_term.gpr
gprbuild -P tests/tests.gpr && ./tests/test_output   # terminal-free
gprbuild -P demo/demo.gpr  && ./demo/main            # interactive, NOT SPARK
```

`tests/test_output` redirects fd 1 through a pipe and asserts the exact bytes;
it needs no terminal and is what stands in for proof here. A change to the
output encoding, the diff application or the colour downgrade needs a case
there. `demo/` is throwaway and nothing depends on it.

## Assumptions that are not portability bugs

Hardcoded ANSI/xterm sequences and no terminfo; Linux/x86-64 `termios` and
`ioctl` constants written out literally (`TCSAFLUSH`, `TIOCGWINSZ`); the documented wide-head/continuation projection; one process, one terminal, with the read-side byte
buffer process-wide and not task-safe because a single host loop owns the read.
All are recorded in the README as v1 assumptions and are revisitable — but they
are decisions, so change them deliberately rather than as a fix.

Build artifacts are separated by `Tui.Mode`, matching tui. Preserve that
separation so a release client cannot reuse the assertion-enabled debug archive.

## Dependencies and clients

Withs `../../libs/tui/tui.gpr`, and nothing else. `git_view` withs both and
drives `Mode`, `Output`, `Input` and `Signals` itself rather than using
`Event_Loop`.

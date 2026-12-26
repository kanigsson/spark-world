# Tui.Input

A byte-at-a-time terminal **input decoder** — raw bytes in, typed key events out
— written in SPARK with functional transition proofs. See **Proof status**
for the exact boundary.

## What it is

`Tui.Input` — a `Decoder` you feed one byte at a time:

```ada
D : Tui.Input.Decoder;
E : Tui.Input.Key_Event;
Avail : Boolean;
...
Feed (D, Some_Byte, E, Avail);     --  Avail => E holds a completed event
```

It recognises printable ASCII, C0 controls (as `Ctrl-<letter>`), UTF-8 multibyte
(assembled into a `Char` code point), CSI sequences (`ESC [ … final` — arrows,
navigation, function keys, and the `ESC [ 1 ; 5 A = Ctrl-Up` modifier encoding),
SS3 sequences (`ESC O x` — application-mode F1–F4 / arrows), SGR mouse reports
(`ESC [ < b ; x ; y M/m` — presses, releases, drag motion and wheel notches, with their
1-based screen position and modifiers; the driver must have asked the terminal
for them), and `ESC <byte>` as an Alt-modified key.

Bracketed paste markers emit `Paste_Start` and `Paste_End` for CSI 200~
and CSI 201~. The host enables reporting with `Tui.Term.Mode.Enable_Paste`.
Payload events still go through the normal decoder. Hosts should treat
them as text and keep them out of command dispatch.

### The two design decisions worth knowing

1. **Byte-at-a-time.** `Feed` consumes exactly one byte and emits at most one
   event. Simplest thing to prove and the natural shape for a state machine; can
   grow a buffer-slice entry point later without disturbing this core.
2. **Time lives in the caller.** A lone `ESC` is ambiguous — the Escape key, or
   the unfinished head of a sequence? The decoder never guesses on a timer. A
   driver that sees no follow-up byte within its timeout calls `Flush`, which
   turns a pending bare `ESC` into `Escape`. `Is_Pending` tells the driver when
   to arm that timeout. This keeps the decoder pure and provable.

## Proof status

`Feed` proves `Follows`: an exact finite-state transition relation over every
admissible decoder state and input byte. The specification independently states
the next parser state, scalar accumulator and pending count, CSI parameters,
emitted event and availability. Mapping tables cover ASCII/control/Alt keys,
CSI/SS3 navigation and function keys, modifiers and SGR mouse reports. Parameter
values stop accumulating above 999 and separators saturate at parameter three.

UTF-8 completion rejects overlong encodings, surrogates and values above
U+10FFFF. Invalid lead bytes produce `Unknown` immediately; an unexpected byte
inside a sequence aborts it and is dropped. `Flush` proves the complete reset
and result, including the absence of an event for every partial sequence other
than a bare ESC. An internal predicate proves accumulator arithmetic in range.

These are functional contracts, proved by GNATprove FSF 16. The native suite
also checks concrete mappings and malformed input; the UTF-8 sweep compares
keyboard events against independently encoded Unicode scalars. Timing and byte
acquisition belong to the driver and remain outside the theorem.

## v1 assumptions (documented, revisitable)

- Invalid lead bytes and invalid completed scalars emit `Unknown`. An aborted
  sequence drops the offending byte without emitting an event or re-feeding it.
- `Ctrl-H` / `Ctrl-I` / `Ctrl-M` alias `Backspace` / `Tab` / `Enter`.
- `Ctrl-<letter>` reports the uppercase code point (e.g. `Ctrl-C` → 67).
- `Alt` + multibyte is not decoded (rare; yields `Unknown`).
- Bracketed paste is not yet handled.

## Where this lives

```
src/tui-input.ads
src/tui-input.adb
tests/src/test_input.adb
demo/src/demo_input.adb
```

The whole library builds, tests and proves as one; see the crate
[README](../README.md) for the commands. To prove this layer alone:

```sh
gnatprove -P tui.gpr -u tui-input.adb
```

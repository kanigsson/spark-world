# Tui.Text

A line index over an immutable byte buffer — bytes in, line spans out — written
in SPARK and proved free of run-time errors. Crate #3 of the TUI ecosystem (see
the parent `ROADMAP.md`). See **Proof status** for exactly what the proofs do and
don't cover.

## What it is

`Tui.Text` builds an index of line boundaries so a pager can fetch "line N" in
O(1). It stores **offsets, not copies**: the caller owns the buffer, the index
records where each line starts and how long it is.

```ada
Idx : Tui.Text.Index (Capacity => 10_000);
...
Scan (Idx, Buf);          --  record every complete (LF-terminated) line
Seal (Idx, Buf);          --  at EOF: finalise an unterminated final line
...
N    := Line_Count (Idx);
Bytes := Line (Idx, Buf, 1);   --  a slice of Buf, no copy
```

### Design decisions worth knowing

1. **Offsets over an externally-owned buffer.** The index never copies content;
   it holds `(Start, Length)` spans. The price is that `Line` takes the buffer
   back as a parameter, with a precondition that it still covers the scanned
   prefix.
2. **Incremental and append-aware.** `Scan` remembers how far it got; call it
   again on a grown buffer (a pipe) and it resumes. Complete lines only — a
   trailing partial line is finalised by `Seal` at end-of-input. This is the
   file-vs-pipe distinction made explicit.
3. **UTF-8-agnostic by design.** `LF`/`CR` bytes can never appear inside a
   multibyte UTF-8 sequence, so splitting on them is byte-safe regardless of
   encoding. Column width and tab stops are a *display* concern owned by the
   `Tui.Width` layer and the pager's layout — deliberately not here.
4. **Bounded, no allocation.** `Capacity` (a discriminant) caps the line count;
   reaching it sets `Truncated` rather than overflowing or allocating.
5. **It says how to build a `Buffer`.** `To_Buffer (String)` and
   `To_String (Buffer)` map byte for byte, applying and assuming no encoding.
   They are here rather than in each caller because a library whose whole input
   is a `Buffer` should answer the first question a caller has; six tests and
   demos had written the same two loops before they existed.

## Proof status

`Build` proves that the index partitions the input into complete LF lines and
an optional nonempty final tail. The `Correct` predicate specifies each exact
span, strips CR only before LF, and rules out gaps, overlaps and embedded LF
bytes. If capacity is exhausted, `Truncated` is true and the retained prefix
still satisfies the same specification. Otherwise every input byte is covered.
`Line` proves its exact source slice, bounds and length. `New_Document`
returns the original bytes with a correct index. The `To_Buffer` procedure
accepts caller-provided storage for large documents; it avoids an array-valued
intermediate on a fixed process stack. Both conversion interfaces prove the
same exact byte mapping.

`Scan` and `Seal` retain their incremental API. Their functional guarantees are
conditional on the old index describing the supplied buffer's prefix. `Scan`
also proves that a nontruncated pending tail has no LF; `Seal` uses that fact to
finalize it. The index stores offsets, so it cannot detect changed historical
bytes. Use `Build` for a fresh immutable document, and keep the documented
append-only discipline for incremental input.

The native suite independently enumerates short strings over printable bytes,
CR and LF with capacities including zero and checks spans, coverage and
truncation. `make prove` treats every unproved check as an error.

## Notes

- A single `Tui.Text` package holds both the index and the scanner. The roadmap
  sketched a `Tui.Text.Lines` / `Tui.Text.Scan` split, but the two are tightly
  coupled (the scanner mutates the index), so consolidating is cleaner — and
  consistent with how `Tui.Input` ended up.
- The shared empty `Tui` root is part of this crate; it exists as a
  compilation unit so children can hang off it, and it is `Pure` and
  empty so it never constrains one.
- A lone trailing `CR` with no following `LF` is kept as content (only a `CR`
  immediately before an `LF` is stripped). Documented v1 behaviour.

## Where this lives

```
src/tui-text.ads
src/tui-text.adb
tests/src/test_text.adb
demo/src/demo_text.adb
```

The whole library builds, tests and proves as one; see the crate
[README](../README.md) for the commands. To prove this layer alone:

```sh
gnatprove -P tui.gpr -u tui-text.adb
```

# shx roadmap

This document records the architectural direction for growing `shx` from a
proved single-file editor into a scalable, extensible Helix-style editor
without giving up its SPARK guarantees.

## Current baseline

The verified core starts at `Editor.Transition` and proves exact behavior for
decoded keys, counted motions, literal search, single-splice edits, undo/redo
eviction, UTF-8/line-ending conversion, draft encoding, and cell-for-cell
screen rendering.

Three design choices kept the first version small and easy to prove:

- `Editing.Text` is a flat `Wide_Wide_String (1 .. 2**18)`. Every splice shifts
  the tail in O(N) time, and `History.Stack` stores up to 128 whole-document
  snapshots within a 16 MiB budget.
- `Document` carries a single `Selection`, and `Transactions.Apply` commits a
  single splice per command.
- `Layout` rebuilds the display index on repaint, and `Host` directly dispatches
  a small, closed set of file and syntax operations.

The sections below relax those limits while preserving the core proof boundary.

## 1. Scalable text buffer (piece table or chunked rope)

Status: proposed. Highest-leverage foundation.

### Contract first

Before changing the representation, separate the **logical text model** from
the **in-memory buffer**:

- Expose a `Ghost => Static` model function returning the logical sequence of
  Unicode scalars `1 .. Length (Buf)`.
- Keep `Replace`, slice extraction, line-start/line-end lookup, and
  `Transactions.Applied` stated in terms of that logical model.
- Existing motion, search, codec, and screen proofs then depend only on the
  buffer's specification, not on flat-array layout.

### Candidate representations

1. **Gap buffer (stepping stone).** Two contiguous segments around a movable
   gap. Preserves most flat-array proof simplicity and gives O(1) local edits,
   but still requires a separate line index and does not give structural
   sharing for history.
2. **Piece table.** An immutable original buffer, an append-only edit buffer,
   and a bounded table of `(Source, Offset, Length, Line_Breaks)` pieces.
   - Fits `shx`'s allocation-free SPARK style using fixed-capacity arrays or
     bounded pools.
   - Eliminates tail shifts on edits and naturally supports undo/redo via piece
     lists or delta records instead of copying whole documents.
   - Cached per-piece line counts speed up line lookup and viewport layout.
3. **Chunked B-tree rope.** Fixed-size leaf chunks (e.g., UTF-8 or scalar
   blocks) organized in a packed B-tree storing subtree scalar counts, byte
   lengths, and line-break counts.
   - Scales to multi-megabyte files with O(log N) splices and O(log N)
     line/offset indexing.
   - Structural sharing gives persistent snapshots for undo trees, background
     draft writing, and read-only plugin views at near-zero copy cost.
   - Can reuse packed-tree proof patterns already established in
     [persistent_btree](../../../libs/persistent_btree/README.md).

### Scope and research link

Start the buffer inside `apps/shx` (moving it to `libs/` only when a second
client such as `spark_review` or `git_view` wants it). Comparing flat array,
gap buffer, piece table, and chunked rope under the same frozen `Replace` /
`Slice` / `Line_Of` contract is also a natural next study for
[proof_frontiers](../../../experiments/proof_frontiers/README.md).

## 2. Proved editor microkernel and plugin architecture

Status: proposed.

A pure monolith keeps GNATprove in a closed world, but an editor's feature
surface is unbounded (languages, formatters, LSP, VCS gutters, custom motions).
Conversely, allowing plugins to mutate buffer internals directly (the
Emacs/Neovim model) destroys core invariants unless every plugin is proved
alongside the core.

`Editor.Transition` already separates pure state transitions from external I/O
by returning typed `Request` values and consuming `IO_Result` via `Complete`.
Generalizing that pattern gives a **Proved Microkernel + Transaction Algebra**
that guarantees buffer integrity even when plugins themselves are unproved.

### Layer 1: The proved microkernel (invariant gatekeeper)

The kernel exclusively owns:

- Buffer contents and UTF-8 / scalar validity
- Strictly monotonic `Revision_Id` counters
- Selection well-formedness (bounds within `1 .. N + 1`, and sorted
  non-overlapping invariants once multi-selection is added)
- Atomic multi-splice transactions, undo/redo history, and crash-safe
  draft/save state

**Core rule:** no plugin ever mutates editor state directly. A plugin receives
an immutable **Snapshot** tagged with `Base_Rev` (text view, selections, path,
metadata) and returns a declarative **Transaction**:

- A sorted, non-overlapping list of splices `(From, Until, Replacement)`
  anchored to `Base_Rev`
- Optional selection updates
- Disjoint **Overlay** data (syntax colors, diagnostics, git-gutter markers,
  virtual annotations), keyed by plugin ID
- Typed **Effect** requests (open a picker, run a declared command, show a
  notice)

All mutations pass through one proved kernel entry point, `Apply_Transaction`,
which checks:

1. `Base_Rev = Current_Rev` (rejecting stale asynchronous edits)
2. Every splice range is valid, sorted, and non-overlapping
3. Total resulting length and history budgets stay within capacity

If any check fails, the kernel **atomically rejects** the transaction and
proves the document, selections, revision, and history remain valid and
unchanged.

**Guarantee:** even arbitrary, unproved plugins cannot corrupt UTF-8, break
selection invariants, desynchronize undo/redo, race across revisions, or crash
the editor core.

### Layer 2: Two complementary plugin mechanisms

1. **Out-of-process capability plugins (unproved extensions, LSP, tools).**
   - Plugins run as separate OS processes (or sandboxes) talking to `Host` over
     pipes or Unix sockets using a proved wire codec (`libs/ion` or
     `libs/json`).
   - Built on [host_io](../../../libs/host_io/README.md), using linear
     descriptor ownership (`Host_IO_Owners`), bounded buffers, mixed polling,
     and monotonic deadlines so a hung or crashing plugin can be terminated
     without leaking resources or blocking the editor.
   - Each plugin runs with declared capabilities (e.g., `Read_Buffer`,
     `Emit_Overlays`, `Propose_Edits`, without ambient filesystem or network
     rights).
   - Unifies LSP servers, external formatters (`gnatformat`), linters, git
     gutters, and third-party plugins under a single protocol.

2. **Provable in-process plugins (modular SPARK and/or fuel-bounded VM).**
   - **Compile-time modular SPARK plugins:** a plugin is a SPARK package
     implementing a pure `Step (View : Snapshot; Event) -> Transaction`
     contract (`Always_Terminates`, `Global => null`). Because GNATprove
     verifies modularly against `.ads` specifications, a plugin can prove its
     own functional guarantees (e.g., *"auto-indent only changes leading
     whitespace"* or *"surround-add is inverted by surround-delete"*) without
     re-proving the kernel, and be composed via a static dispatch table.
   - **Optional fuel-bounded bytecode/macro VM:** for runtime-loaded user
     keymaps, motions, and macros, a tiny pure interpreter proved in SPARK to
     be memory-bounded, total, and terminating within a fuel limit, emitting
     only `Transaction` values.

### Composition and interference

Proving individual plugins does not automatically resolve conflicts when two
plugins react to the same event. Keep composition explicit:

- **Overlays never conflict with edits.** Read-only plugins (syntax,
  diagnostics, blame/diff gutter) write only to their own overlay layer and
  are invalidated or remapped by `Revision_Id`.
- **Editing plugins run in a deterministic pipeline.** Each step sees the
  previous step's committed `Revision_Id`, and asynchronous proposals whose
  `Base_Rev` no longer matches are rejected cleanly rather than silently
  merged.

## 3. Toward a daily-driver Helix-style editor

Ordered roughly by leverage, reusing existing `spark-world` libraries where
they fit:

1. **Multi-selection and multi-splice transactions.** Generalize `Selection`
   to a bounded, sorted, non-overlapping selection list and `Transactions` to
   atomic multi-splice commits (`s`, `S`, `C`, `,`, `Alt-,`, `(` / `)`).
2. **Core Helix editing vocabulary.** Regex search and select-within-selection
   (via [spark_re](../../../apps/spark_re/README.md) or
   [spark_patterns](../../../libs/spark_patterns/README.md)), match mode (`mm`,
   `miw`/`ma(`, surround `ms`/`md`/`mr`), `f`/`t`/`F`/`T`, `Alt-;`, `>`/`<`,
   `J`, comment toggle, and `.` repeat.
3. **Multi-buffer workspace and pickers.** Multiple open buffers, split panes
   ([tui](../../../libs/tui/README.md)), file/buffer/grep pickers
   ([fuzzy](../../../apps/fuzzy/README.md) + `spark_re`), jump list (`Ctrl-o`/`Ctrl-i`),
   and `:rl` reload on external modification.
4. **System and display ergonomics.** System clipboard
   ([tui_term](../../../libs/tui_term/README.md)), multiple registers, shell
   piping `|` (`host_io`), line numbers and git-diff gutter
   ([git_changes](../../../libs/git_changes/README.md)), soft wrap, grapheme
   width handling, configurable indentation/themes
   ([ini_settings](../../../libs/ini_settings/README.md)), half-page scroll,
   and view centering (`zz`/`zt`/`zb`).
5. **LSP and structural syntax.** Diagnostics, go-to-definition, hover, rename,
   completion, and format-on-save hosted as out-of-process capability plugins
   feeding the microkernel's overlay and transaction APIs.

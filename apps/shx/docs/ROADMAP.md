# shx roadmap

The aim is a dependable personal editor with a functionally proved editing
core. This is a working plan. Day-to-day use determines which features are
worth adding. Later extension mechanisms are research ideas.

## Order of work

1. **Everyday editing, as needed.** Clipboard integration, missing motions
   and small fixes can land whenever an actual workflow calls for them.
2. **Logical text and atomic multi-splice transactions (implemented).**
   The proved core supports batches with one directed selection. Existing
   commands keep their in-place edits and insert grouping.
3. **Multiple selections and Helix commands.** Define primary selection,
   ordering, direction and merging before adding select-all-matches and
   simultaneous typing. Extend history and draft formats with those rules.
4. **Multiple buffers.** Start with switching between files, a jump list
   and independent undo, dirty state, recovery, locks and save conflicts.
   Share the clipboard. Budget history across files before duplicating
   today's two 16 MiB stacks per buffer. Add pickers and panes as needed.
5. **Statically linked SPARK extensions and overlays.** Try aligning Ada
   arrows, comment toggling, spec/body switching and highlighting a word.
   Use those clients to discover the smallest useful interface.
6. **External tools.** Try a formatter returning a proposed edit and
   GNATprove returning diagnostics. Keep the host responsible for I/O,
   resource limits and effect authorization.
7. **Scalable storage, when measurements warrant it.** Move this earlier
   if file size or latency becomes a problem. Measure edits, indexing,
   highlighting, history and draft encoding separately on real files.
8. **Optional LSP and runtime extensions.** Revisit the VM and DSL only
   if the static and external interfaces leave a real need.

## Everyday editing

- **Soft wrapping (implemented).** Enabled by default for all files.
  `:nowrap` disables it for the current session. Vertical motions follow
  screen rows. Line commands continue to operate on file lines.
- Line numbers are on by default. `:nonumber` hides them for the session.
- `zz`, `zt` and `zb` position the view. [E-ink mode](../README.md#e-ink-mode)
  adds page-oriented scrolling, monochrome styling and a redraw limit.

## Logical text and transactions

[Editing](../src/editing.ads) owns the flat buffer of 262,144 characters.
Its proof model is the active sequence of Unicode scalars. Clients use
`Element`, `Slice`, `Start`, `Finish` and `Line_Of` for reads. A replacement
preserves the prefix before its range and the suffix after it.

[Transactions.Apply_Batch](../src/transactions.ads) takes a content
revision, a list of `(From, Stop, Size)` descriptors and one string holding
the replacements in order. For example, given `abcdef` at revision `Base`,

```ada
Transactions.Apply_Batch
  (W, Base, [(2, 4, 2), (5, 6, 0), (7, 7, 1)], "XY!", Result);
```

produces `aXYdf!`. The directed selection `(7, 3)` becomes `(7, 2)`.
One undo restores `abcdef`, the selection and the original content ID.
The revision allocator keeps advancing across branches.

- Ranges are one-based and half-open in the original text. The next range
  must start at or after the previous stop. Insertions at the same position
  keep proposal order and precede a replacement starting there.
- Each endpoint follows its original character through insertions, including
  the virtual cell at EOF. Inside a replaced range it lands at the start of
  the replacement, or at the deletion boundary if the replacement is empty.
- [Editing.Splices](../src/editing-splices.ads) builds the output in a
  separate flat buffer. Capacity applies to the final text. A later deletion
  can make room for an early insertion. A mismatched revision, invalid range,
  malformed payload or exceeded limit leaves the whole book unchanged.
- The descriptors must consume the payload exactly. Payloads contain Unicode
  scalars with LF line endings. NUL and CR are rejected. The descriptor
  count and total number of inserted scalars are each bounded by 262,144.
- A batch consisting solely of empty insertions, including an empty list,
  changes nothing. Any other accepted batch creates one revision and one
  undo group, clears redo, preserves the register and requests a checkpoint.
  Replacing text with identical text still counts as an edit.

The batch API is synchronous and works on a single book. It has no key
binding yet. The next step is to define how commands produce a batch and
where each resulting selection belongs.

## Storage alternatives

A faster splice alone leaves full-document work in `Layout.Build` on
repaint and `Host.Highlight` on revision changes. Compare end-to-end latency,
memory and proof maintenance under the same logical contract.

1. **Gap buffer (optional comparison).** Two contiguous segments around a movable
   gap. Preserves most flat-array proof simplicity and gives O(1) local edits,
   but still requires a separate line index and does not give structural
   sharing for history.
2. **Piece table (first candidate).** An immutable original buffer, an append-only edit buffer,
   and a bounded table of `(Source, Offset, Length, Line_Breaks)` pieces.
   - Fits `shx`'s allocation-free SPARK style using fixed-capacity arrays or
     bounded pools.
   - Eliminates tail shifts on edits and naturally supports undo/redo via piece
     lists or delta records instead of copying whole documents.
   - Measure fragmentation and define compaction and reclamation under
     bounded storage. Fast lookup across many pieces needs an index.
3. **Chunked B-tree rope (research).** Fixed-size leaf chunks (e.g., UTF-8 or scalar
   blocks) organized in a packed B-tree storing subtree scalar counts, byte
   lengths, and line-break counts.
   - Aim for logarithmic navigation. Include inserted text, affected leaves,
     rebalancing and reclamation in edit costs.
   - Structural sharing gives persistent snapshots for undo trees, background
     draft writing, and read-only plugin views at near-zero copy cost.
   - Can reuse packed-tree proof patterns already established in
     [persistent_btree](../../../libs/persistent_btree/README.md).

### Scope and research link

Keep the buffer inside `apps/shx` until a second client such as `spark_review`
or `git_view` wants it. Comparing flat array,
gap buffer, piece table, and chunked rope under the same frozen `Replace` /
`Slice` / `Line_Of` contract is also a natural next study for
[proof_frontiers](../../../experiments/proof_frontiers/README.md).

## Extension design, after the first clients

The ideas below are proposals. No extension mechanism has been implemented.

The useful boundary is a read-only snapshot and a proposed transaction.
Only the proved core may change document state. Start with ordinary Ada
packages. Keep the snapshot and transaction interface usable without a
plugin loader, a protocol or a VM.

### Identity, validation and trust

Separate buffer identity, content identity and generation. Undo restores
a content ID, which is useful for saved-state tracking. An asynchronous
proposal must also identify the open buffer instance and the generation
of the inputs it read, including selection or path when relevant. Reject
stale proposals even after edit/undo or closing and reopening a file.

Validate text, ranges, replacement lengths, selection updates and resource
limits before publication. Keep overlays separate and versioned. Route
typed effects through explicit host authorization. A valid edit can still
delete wanted text. The core proves the specified state transition.
Plugin intent, host isolation, filesystem durability and responsiveness
require independent checks.

### Possible extension mechanisms

1. **Out-of-process capability plugins (unproved extensions, LSP, tools).**
   - Plugins run as separate OS processes (or sandboxes) talking to `Host` over
     pipes or Unix sockets using a proved wire codec (`libs/ion` or
     `libs/json`).
   - Built on [host_io](../../../libs/host_io/README.md), using linear
     descriptor ownership (`Host_IO_Owners`), bounded buffers, mixed polling,
     and monotonic deadlines so a hung or crashing plugin can be terminated
     without leaking resources or blocking the editor.
   - Check declared capabilities such as `Read_Buffer`, `Emit_Overlays` and
     `Propose_Edits`. Restricting filesystem or network access requires
     enforcement by the host OS.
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

### Which plugins belong in the VM vs. out-of-process

A VM could run short, deterministic hooks synchronously on each keystroke.
Keep heavy or stateful work in separate processes.

**Good fit for the VM (single-buffer, pure, subject to measurement):**

- Custom motions and text objects (select an Ada `Pre`/`Post` contract block,
  jump to the next `Loop_Invariant`, select balanced delimiters or indented
  blocks).
- Deterministic text transforms (align `=>` or `:=`, toggle `--  ` / `# `
  comments, smart indentation on Enter, surround/unsurround, reflow comments
  to 79 columns, sort or deduplicate lines).
- Lightweight lexical or viewport overlays (matching brackets, highlight all
  occurrences of the word under the cursor, trailing whitespace, 80-column
  ruler, `TODO`/`FIXME` badges).
- Keymap and workflow glue (inspect cursor, selection, or filename and emit a
  typed `Effect` such as `Open_File` or `Invoke_Plugin`).
- Pre-save guards and cleanup (strip trailing spaces, ensure a final newline,
  warn on stray `pragma Assume` or debug output).

**Poor fit for the VM (use out-of-process capability plugins instead):**

- Language servers (`ada_language_server`, `clangd`, `rust-analyzer`) with
  multi-file indices and persistent JSON-RPC sessions.
- External tool runners and formatters (`gnatprove`, `gnatformat`, `gprbuild`,
  `git`, `spark-rg`) that require subprocesses, filesystem access, or long
  runtimes.
- Tree-sitter or other large incremental parsers.
- Network, clipboard, AI integrations, or rich multi-pane interactive UIs.

For example, a key binding could look up the enclosing subprogram and emit
`Effect.Invoke_Plugin ("gnatprove", ...)`. An external plugin would run
the tool via `host_io` and stream proof results back as overlays.

### Fuel-bounded bytecode VM and source DSL

Validating bytecode in the SPARK core would let us prove interpreter safety
independently of the DSL compiler. Correct translation of a user's script
would remain a separate question.

**Proposed bytecode ISA**

- Flat, register-based ISA (~25–30 opcodes) with fixed-size scalar registers
  (`Int`, `Pos`, `Scalar`, `Bool`), bounded instruction storage, no dynamic
  heap, and no pointers.
- A bounded scratchpad buffer (`Wide_Wide_String`) for constructing
  replacement text or effect arguments.
- **Load-time verifier** checking opcode bounds, register types, and jump
  targets once on load.
- **Runtime fuel counter** decremented on every step, proving
  `Always_Terminates` directly via `Loop_Variant (Decreases => Fuel)`.
- Narrow host helper opcodes:
  - *Read-only snapshot queries:* `BUF_LEN`, `CHAR_AT`, `LINE_START`,
    `LINE_END`, `FIND_ON_LINE`, `SEL_COUNT`, `SEL_GET`, `PATH_SLICE`
  - *Scratchpad builders:* `SCRATCH_CLEAR`, `SCRATCH_PUSH_CHAR`,
    `SCRATCH_PUSH_SLICE`, `SCRATCH_PUSH_CONST`
  - *Write-only proposal emitters:* `EMIT_SPLICE`, `EMIT_SEL`,
    `EMIT_OVERLAY`, `EMIT_EFFECT`

The interpreter would have a pure, terminating SPARK entry point.

```ada
function Run
  (Prog : Verified_Program; Snap : Snapshot; Fuel : Positive) return Proposal
with Global => null, Always_Terminates;
```

Validate the output exactly like any external proposal. Charge helper
operations for data scanned, copied and emitted. Instruction fuel alone
proves termination only if each helper terminates. Interactive latency
still needs measurement.

**Source DSL (compiled to bytecode):**

A small, statically typed, expression-oriented language with no direct state
mutation and no I/O — only read-only `Snapshot` queries and `emit` statements:

```text
-- Align '=>' across selected lines
plugin align_arrows (snap : Snapshot) -> Transaction
  s     := snap.selection(0)
  first := snap.line_start(s.first)
  last  := snap.line_end(s.last)
  col   := 0

  for line in snap.lines(first, last) loop
    p := snap.find_on_line(line, "=>")
    if p.found then
      col := max(col, p.pos - line.first)
    end if
  end loop

  for line in snap.lines(first, last) loop
    p := snap.find_on_line(line, "=>")
    if p.found and p.pos - line.first < col then
      emit splice(p.pos, p.pos, repeat(' ', col - (p.pos - line.first)))
    end if
  end loop
end

-- Toggle between Ada spec and body via a typed Effect
plugin alt_ada_file (snap : Snapshot) -> Transaction
  if snap.path.ends_with(".ads") then
    emit effect Open_File(snap.path.drop_suffix(4) & ".adb")
  elsif snap.path.ends_with(".adb") then
    emit effect Open_File(snap.path.drop_suffix(4) & ".ads")
  else
    emit effect Notice("Not an Ada spec or body")
  end if
end

-- Highlight all occurrences of the current word in the viewport
plugin highlight_word (snap : Snapshot) -> Overlays
  word := snap.word_at(snap.selection(0).head)
  if word.len = 0 then return end if

  for hit in snap.find_all(snap.viewport_first, snap.viewport_last, word) loop
    emit overlay(hit.first, hit.last, Style_Match)
  end loop
end
```

### Composition and interference

Proving individual plugins does not automatically resolve conflicts when two
plugins react to the same event. Keep composition explicit:

- **Overlays do not mutate text.** Read-only plugins (syntax,
  diagnostics, blame/diff gutter) write only to their own overlay layer and
  are invalidated or remapped using the relevant snapshot identity.
- **Editing plugins run in a deterministic pipeline.** Each step sees the
  previous step's committed state. Reject proposals with stale inputs.

## Feature ideas by area

These are candidates for the phases above. Reuse existing libraries where they fit.

1. **Multiple selections.** Generalize `Selection` to a bounded, sorted,
   non-overlapping selection list. Use `Apply_Batch` for simultaneous edits
   and add selection commands (`s`, `S`, `C`, `,`, `Alt-,`, `(` / `)`).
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
   piping `|` (`host_io`), git-diff gutter
   ([git_changes](../../../libs/git_changes/README.md)), grapheme
   width handling, configurable indentation/themes
   ([ini_settings](../../../libs/ini_settings/README.md)) and half-page scroll.
5. **LSP and structural syntax.** Diagnostics, go-to-definition, hover, rename,
   completion, and format-on-save hosted as out-of-process capability plugins
   feeding the editor's overlay and transaction APIs.

# shx

Start with `Editor.Transition` for the SPARK contract of one decoded key.
`Keymap` defines the grammar. `Editing` and `Commands` define motions, search
and splices. Positions index Unicode scalars from 1. Selections include both
ends and may reach the virtual cell at N + 1. A splice excludes its stop.
Only `Editing` knows the storage layout. Frame contracts cover the active
prefix `Model (B, N)`. Spare capacity has no editor semantics.

`Editing.Splices` specifies batches over the original text. Keep the
in-place path consistent with its `Single` theorem. `Transactions.Apply_Batch`
starts its own undo group. Its base revision identifies content within
the current book. See `docs/ROADMAP.md` for ties and endpoint mapping.

`Transactions` and `History` own edits and the two bounded snapshot stacks.
Keep the revision counter monotonic across undo and branching. The saved
revision and the syntax cache both depend on it. Keep large buffers in
`Host` at library level. Use static contracts for mathematical iteration,
whole-state comparisons and quantified array properties.

`Codec` and `Drafts` define the byte formats. `Layout` and `Screen` produce
the in-memory frame given a color per scalar. `Host` caches both logical
and visual coordinates by revision, width and layout options. Refresh
them before motions and view commands that need them, even in a burst of
input between repaints. `Editor.Scrolled` handles explicit placement and
jumps. `Layout.Follow_Top` keeps the cursor visible on repaint. E-ink mode
affects that policy and styling without changing the coordinate maps.

The deliberate SPARK exclusions are `Host` for I/O dispatch, caching and
syntax highlighting, `Storage` for paths, fingerprints and file calls, and
`Shx` for the terminal loop and timers.
`files.c` owns Linux locking, file checks and same-directory publication.

Run `make test-contracts` to exercise the adapter calls with runtime contracts.
The PTY suite redirects XDG_STATE_HOME into its fixture. Keep it isolated.
`make prove` and `make flow` scope results to this app. The shared terminal
and syntax libraries have their own targets.

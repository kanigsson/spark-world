# shx

A single-file terminal editor for Linux, with Helix-style selection followed
by action. From the repository root, run

```sh
make -C apps/shx
apps/shx/bin/shx /tmp/example.adb
```

Type `i` to insert text and Escape to return to normal mode. Try `gg`, `x`,
`y`, `p` to duplicate the first complete line and `u` to undo. Type `:wq`
and press Enter to save and exit.

## Keys

| Keys | Action |
| --- | --- |
| `h j k l`, arrows | Move left, down, up, right by character or screen row |
| Page Up, Page Down | Move and scroll by one screen of text, keeping the preferred column |
| `w e b` | Select a word with trailing space, through a word end, or back to a word start |
| `zz zt zb` | Place the cursor row in the center, at the top or at the bottom |
| `gg ge gh gl` | First line, last line, line start, line end |
| `v`, Escape | Toggle selection extension, return to normal mode |
| `x % ;` | Select line including newline, select all, collapse at head |
| `i a`, `I A` | Insert before or after selection, at line start or end |
| Ctrl-W | In insert mode, delete back to the previous word start using the same boundaries as `b` |
| `o O` | Open a line below or above |
| `d c r` | Delete, change, or replace each selected character with the next key |
| `y p P` | Yank to the editor register, paste after or before |
| `u U` | Undo or redo one change, grouping a whole insert session |
| `/`, `n N` | Search literal text with wraparound, next or previous match |
| `:nowrap` | Disable soft wrapping for this session |
| `:eink :noeink` | Enable or disable e-ink mode for this session |
| `:nonumber` | Hide line numbers for this session |
| `:w :q :wq` | Write, quit if saved, write and quit |
| `:stash :q!` | Quit keeping a recovery draft, or quit discarding it |

Motions accept counts, e.g. `3j`, `2x`, `42gg`. The gold cell marks the
selection head and turns green in insert mode. The bottom rows show mode,
`[+]` for changes, line and display column, filename, prompts and errors.

Use `zz` to center the cursor without changing the selection. A count
jumps to a file line first, so `42zt` puts line 42 at the top. Near the
start of the file, the view stops at line 1. Near the end it can leave
blank rows below the text. Searches and `gg` or `ge` jumps center their
destination automatically when it lies outside the current view.

Long lines wrap at spaces and tabs in all files. A word wider than the
available space on a fresh row continues on the next row. Wrapping changes
only the display and never inserts line breaks. Use `:nowrap` to scroll
horizontally instead. Each session starts with wrapping enabled.

`j`, `k`, Up, Down and paging move by screen rows and keep the preferred
display column. The status bar, `gg`, `gh`, `gl` and `x` use file lines.

Line numbers appear on the first row of each file line when the terminal
is at least 20 columns wide. Use `:nonumber` to give that space back to the
text. The status bar still shows the cursor's line and column.

Enter copies leading indentation. Tab inserts a tab, displayed at four-column
stops. In terminals supporting bracketed paste, pasted text is one insertion
at the cursor, without automatic indentation. The decoder handles text, tabs
and newlines. Other control sequences may be dropped. On terminals without
bracketed paste, enter insert mode before pasting plain text.

## E-ink mode

Type `:eink` and press Enter. The editor uses the terminal's default
colors, inverse video for the cursor, underlining for the selection and
bold for syntax highlighting. The status bar uses fixed-width positions
in both modes so the filename stays still as you move.

Crossing the top or bottom of the view moves about two thirds of a page,
leaving some of the previous text visible. This also gives you room
to type at the end of the file. Page Up and Page Down still move a full
page. During rapid input, shx keeps processing keys and spaces incremental
repaints at least 80 ms apart. The last update can appear a little later.

Use `:noeink` to restore normal scrolling, colors and redraw timing.
Neither command changes wrapping or line numbering.

## Saving and recovery

The original changes only on an explicit write. A private draft under
`$XDG_STATE_HOME/shx/` (default `~/.local/state/shx/`) stores a fingerprint
of the opened file, selection and unsaved text. Its name is derived from the
absolute filename. A lock prevents another shx session using the same state
directory from sharing that draft.

With pending edits, shx aims to replace the draft every half second and
checks again on orderly termination. A sudden kill can lose recent changes.
On reopening the same path, press `r` to restore, `d` to discard, or `q` to
leave the draft untouched. Undo after restoring returns to the version on disk.
If the file changed since the draft was made, inspect both versions before
writing. A subsequent save replaces the version you opened.

Writes stage a complete file in the destination directory, sync it and rename
it into place. An existing document must belong to you and be writable. shx
checks its bytes against the last open or save and refuses a detected conflict.
Use `:stash` to keep your edits in that case. Independent writers can race the
last check. A new file uses no-replace publication and private permissions.
Replacement preserves ordinary permission bits and group, but changes inode
and does not copy extended attributes or ACLs. A kill may leave a staging file.
Directory entries are not synced, so power-loss durability is outside scope.

## Current limits

- One buffer, one selection, one internal register. Undo and redo each keep
  up to 128 snapshots within a 16 MiB text budget. Search accepts 256 characters.
- Up to 262,144 Unicode scalar values, UTF-8 without NUL, uniform LF or CRLF,
  with or without a final newline. Only regular files with one link or new
  paths are supported. Final symlinks are refused.
- Motions use scalar positions. Combining characters and controls are shown
  as placeholders. Non-ASCII word characters share one class.
  The viewport uses at most 120 rows by 300 columns.
- [Source_Syntax](../../libs/source_syntax/README.md) supplies lexical
  highlighting, including Ada/SPARK. Token colors are cached by revision.
  The display index also depends on terminal width, wrapping and line numbers.
  There is no language server.

## Verification

Run `make test`, `make test-contracts`, `make flow`, `make prove` and
`make format-check` here. The PTY tests drive the executable, including
reopening a draft after SIGKILL and checking external write conflicts.

The SPARK proof starts with a decoded key. [Editor.Transition](src/editor.ads)
specifies the resulting text, selection, mode, prompts, paste state, history,
register, revision and I/O request. The key table and single-step motion
rules are executable specifications of shx's Helix-style behavior. The proof
covers counted motions, nearest literal hits and misses in both directions,
exact edit contents, buffer limits, insert grouping, undo and redo, and
eviction under both history limits.

The core also supports [atomic batches of replacements](docs/ROADMAP.md#logical-text-and-transactions)
for future editing commands. The native tests exercise the batch API directly.
The proof covers the exact resulting text, both selection endpoints, rejection
without side effects and restoration by one undo. The editor still exposes
one selection and the keys above.

The proof also covers state changes given file operation results, UTF-8 and
line-ending conversion, draft contents and validation, cursor visibility,
the logical and wrapped indexes, and the value of every cell in the
in-memory frame given syntax colors. Encoding and decoding each have a
contract for their direction. The PTY suite checks round trips through real
files.

The app proof uses the shared TUI contracts. Syntax classification, cache
validation, I/O dispatch, paths and fingerprints, filesystem and terminal
operations, and timer and signal handling remain outside it.
See [AGENTS.md](AGENTS.md) and
[docs/ROADMAP.md](docs/ROADMAP.md) for the core interfaces and future work.

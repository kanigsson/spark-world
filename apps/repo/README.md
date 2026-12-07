# repo

Inspect changes and carry an exact location from search into a file view.
Build with `make build` and put this project's `bin/` on PATH. The public
CLI uses Python 3's standard library and calls the sibling Ada executable.
Run it anywhere inside the repository. Input paths are repository-relative.

```sh
repo changes --base main --at HEAD
repo search 'pragma Assume' --added --base merge-base:main --at HEAD --path src
repo search 'obsolete' --removed --base HEAD --at index --json
ref=$(repo search 'old diagnostic' --path src --unique --refs) &&
  repo show "$ref" --context 4
repo show src/example.adb --at HEAD --lines 8..15
```

Worktree is the default endpoint, HEAD the default comparison base. Use
`--base index --at worktree` for unstaged changes. A merge-base comparison
requires a unique best ancestor. Plain search covers tracked text files.
Added and removed are the new and old sides of Git's zero-context changed-line
spans. A pure rename has no added lines. Search is case-sensitive, single-line
and literal, includes overlapping occurrences, and skips binary data and links.
An explicit worktree path can name an untracked file. A final symlink can be
inspected as link text.

A path view starts with lines 1–40. If more lines follow, the footer gives the
total and the next `--lines` range. For an explicit selection or a reference,
a partial-view footer reports the lines actually displayed, including context.
`changes` reports insertions at their new line number, deletions at their old
line number, and replacements with both ranges.

Use `search --path PATH` to restrict results to a repository-relative file or
directory. Repeat it to search several locations in one pass. Names are literal,
including glob characters. An added-line search uses the new path of a rename;
a removed-line search uses the old path. Rename detection spans the comparison
even when only one of those paths falls inside the requested directory.

Use `search --unique` when a script needs exactly one occurrence in the
selected files and lines. Zero matches or a second occurrence produces a
diagnostic on stderr, exits with status 1 and leaves stdout empty. Overlapping
occurrences count separately. Use `--limit` to take the first matches when
several are acceptable.

`--refs` emits one versioned, shell-safe reference per result. References carry
the worktree root and Git directory, endpoint, raw path, entry kind, SHA-256
of observed bytes and zero-based half-open byte range. A tree reference pins
its tree object. Worktree and index references check the file when reopened.
Lines start at one. `show --bytes A..B` selects bytes including A and excluding
B. An empty range selects an insertion point.

`search --json` emits JSON Lines, followed by an end record with an explicit
`truncated` flag. The default limit is 100 hits. A search preview carries up
to 240 bytes from the matching line. `show --json` returns the reference and
context text; its `line` is the first displayed line. UTF-8 strings appear
directly; other byte strings use a null field and a sibling `*_base64` field.
`changes --json` emits the existing [git_changes comparison
document](../../libs/git_changes/docs/machine-protocol.md). Exit status 0 means
success, including an empty ordinary search. Status 1 means a uniqueness
requirement failed, 2 indicates an error and 3 a stale reference.

## Editing

```sh
ref=$(repo show src/example.adb --lines 8..10 --refs)
repo edit "$ref" --replacement-file new-lines.txt --preview
repo edit "$ref" --replacement-file new-lines.txt --apply
```

Preview is the default. `--replace TEXT` supplies literal bytes; an empty
string deletes the selection. `--replacement-file -` reads stdin.
Only worktree regular files are editable. Preview emits a unified diff.
Apply reads the whole current file under the same root lock as `spark-patch`,
checks it against the observed bytes, and publishes one file by rename.
Regular permission bits are preserved. The index is untouched. Other writers
using this publisher share its lock; independent writers must be quiescent
during publication. POSIX rename supplies atomic file replacement, while
an arbitrary writer can race the final check. See the
[patch publisher](../../apps/spark_diff/README.md) for filesystem assumptions.

`make prove` checks the new SPARK core, including the contract that replaying
the preview reconstructs the requested splice. It uses the checked renderer
in `spark_diff`. Git capture, the filesystem, hashing, UI and process I/O are
adapter boundaries. The edit limit is the renderer's `Unified_Rows.Max_File`
(67,108,799 bytes on a 32-bit Integer target), applied to both file versions.

For changed lines in a worktree, the reader checks that Git's compared blob
matches the observed bytes, either directly or after CRLF normalization. A
clean filter that produces a different representation yields an explicit
error; selecting the index or a commit uses Git's stored representation.

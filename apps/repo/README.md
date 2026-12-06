# repo

Inspect changes and carry an exact location from search into a file view.
Build with `make build` and put this project's `bin/` on PATH. The public
CLI uses Python 3's standard library and calls the sibling Ada executable.
Run it anywhere inside the repository. Input paths are repository-relative.

```sh
repo changes --base main --at HEAD
repo search 'pragma Assume' --added --base merge-base:main --at HEAD
repo search 'obsolete' --removed --base HEAD --at index --json
ref=$(repo search 'old diagnostic' --limit 1 --refs)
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
success, including an empty search, 2 indicates an error and 3 a stale reference.

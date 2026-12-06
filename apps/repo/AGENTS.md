# repo

Keep byte search, line navigation and range replacement in `Repo_Text`. Its
functional contracts are checked by `make prove` with GNATprove FSF 16.
The Git adapter supplies file contents and changed spans. The Python entry
point handles arguments, opaque references, JSON and terminal rendering.
`make test` drives the installed pair of entry points against disposable repos.

`Repo_Search.Eligible` defines a result from literal bytes and membership of
the starting line in the supplied spans. `Next` proves earliest occurrence or
EOF, and `Page` chains those exact results through a resumable cursor. Keep
the CLI on this implementation. `Repo_Edits.Preview` connects the byte splice
to the validated unified-diff renderer; the layout proposed by the CLI is
outside the proof.

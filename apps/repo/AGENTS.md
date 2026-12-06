# repo

Keep byte search, line navigation and range replacement in `Repo_Text`. Its
functional contracts are checked by `make prove` with GNATprove FSF 16.
The Git adapter supplies file contents and changed spans. The Python entry
point handles arguments, opaque references, JSON and terminal rendering.
`make test` drives the installed pair of entry points against disposable repos.

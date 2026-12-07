# Source syntax

A lightweight lexical policy over `Tui.Text.Buffer`, shared by the Git
explorer and pager-style diff viewer. Recognizes Ada/SPARK, Python and OCaml,
plus the explorer's existing lightweight language families.

`Lexing.Highlight` classifies a complete file, preserving multiline strings and
nested OCaml comments across lines. The two revisions must be lexed separately.
This is Silver SPARK: memory safety and termination are proved; token correctness
is checked by native tests. It does not parse, typecheck or establish program
semantics. Existing line-oriented explorer APIs remain available.

`make build`, `make test`, `make prove`, `make flow` and `make format-check`
provide the usual repository entry points.

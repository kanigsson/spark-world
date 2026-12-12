# spark-smt

`Sexprs` stores one command. Keep only copied names and compiled terms in
the session. Scope marks truncate the declaration and constraint tables.
Queries read the last model and must leave those tables unchanged.

In `Constraints`, logical IDs grow upwards and theory atom IDs downwards.
`Check` moves atoms to the prefix expected by the library. Variable 1 before
renumbering represents true, IDL vertex 1 anchors zero, and EUF terms 1
and 2 represent true and false. Keep these conventions separate.

Keep protocol tests small because assertion builds evaluate ghost search.
Use the ordinary build for differential tests and benchmarks.

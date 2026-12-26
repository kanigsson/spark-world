# shx

`Editing` and `Commands` are the SPARK core. Positions index Unicode scalars
from 1. A selection includes both ends, with a virtual cell at N + 1. A
replacement excludes its stop. Keep those conversions in the core. Frame
contracts apply to the active text, not unused capacity.

`Editor` is the Ada session adapter for key dispatch, unbounded strings and
snapshot vectors. A revision identifies immutable content even across undo.
Keep the serial counter monotonic so branching cannot reuse a saved revision
or a cached screen index. `Screen`, `Storage` and `Shx` are outside SPARK for
rendering, file operations and the terminal loop. `files.c` owns the Linux
lock, regular-file checks and same-directory publication.

Use `make test-contracts` to check session calls against the core contracts.
The PTY suite redirects XDG_STATE_HOME into its fixture. Keep it isolated.
`make prove` and `make flow` scope results to this app. The shared terminal
and syntax libraries have their own targets.

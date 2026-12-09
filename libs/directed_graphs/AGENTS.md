# directed_graphs

Keep graph storage, workspaces and witness buffers caller-owned. The normal
build must handle deep graphs on a small stack. In particular, initialize
discriminated record fields separately to avoid graph-sized aggregate
temporaries in GNAT.

The proofs use reachability witnesses and closure. Preserve both directions
when changing the result contracts. The assertion-enabled build checks the
ghost invariants at runtime, so its exhaustive test uses smaller graphs.

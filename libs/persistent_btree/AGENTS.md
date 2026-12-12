# persistent_btree

Keep the file primitives in `src/b_plus_trees-files-io.adb`. This separate
body is deliberately outside SPARK. Changes must preserve the physical frame
and durability contracts declared in `src/b_plus_trees-files.adb`. Only the
selector may rely on failure-atomic writes.

Run both test modes and the combined proof. `tests/pair_client` proves a
transaction using only public contracts. The test executable wraps pwrite and
fsync at link time. When changing the protocol, update the call sequence in
`tests/test_tree.py` and check the expected recovered map at each step.

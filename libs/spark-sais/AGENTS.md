# spark-sais

Keep the Alire crate self-contained. Its test action also runs in a client’s
standalone checkout, so the test project carries its own assertion counter.
The public Ada packages are `Suffixes.Arrays` and `Suffixes.BWT`. To publish a
release, run `alr publish` from this directory at the pushed release commit.
Alire records the crate’s subdirectory in the index manifest.

The proof uses the separate Alire manifest in `verification/`. Keep `-U` in
`scripts/prove.sh` to cover uncalled ghost units and all generic instances.
Retain `src/induced/LICENSE.bbwt` with the induced sorter.

The workspace path keeps input-sized runtime arrays in caller storage.
Keep `Workspace_Bytes` in step with the private layout. The normal test
action reuses one workspace on three 1 MiB inputs under a small stack.

The [BWT experiment](../../experiments/BWT/README.md) has the original proof
notes, corpus benchmarks and external reference drivers. Its core and induced
Ada sources matched this crate byte for byte at import.

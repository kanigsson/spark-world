# Proof boundary and Silver objective

The Silver objective applies to `Git_Changes.Core.Validation`,
`Git_Changes.Core.Raw`, `Git_Changes.Core.Hunks`, `Git_Changes.Core.Blame`
and `Git_Changes.Core.Correspondence`.  These units parse and validate
bounded byte strings, advance cursors, convert decimal fields, construct
side-aware ranges, and map a line across a list of changed regions.  The
blame unit parses the header line of each porcelain entry; the key lines
that follow it are read outside the core, as the history and snapshot
listings are.  Their normal control flow does not use
exceptions, allocation, unchecked conversion, operating-system state, or
foreign code.

The following are deliberately outside the claim:

- process creation, temporary files, filesystem and environment access,
  including symbolic-link resolution in the working tree;
- owned `Ada.Containers` and `Unbounded_String` values;
- GNAT's SHA-256 implementation used for stable join keys;
- Git's diff algorithm and the correctness of Git output, including the
  listing, history, and search output the snapshot and history surfaces
  parse;
- resource exhaustion and `Storage_Error`;
- atomicity of a concurrently changing index or working tree.

The adapter validates every raw record and hunk before copying it into the
owned model.  It fingerprints the index around worktree captures and reports
visible staleness according to the configured policy.  GNATprove evidence is
produced by `scripts/prove.sh`; compiler warnings, tests, and differential
checks remain necessary because Silver is not a functional-correctness claim
for Git's formats.

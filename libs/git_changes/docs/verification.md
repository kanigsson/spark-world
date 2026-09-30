# Verification snapshot

Validated on 2026-09-30 with the project-local Alire environment:

- GNAT FSF 16.1.0 (`gnat_native=16.1.0`);
- GNATprove FSF 16.1.0 and Why3 1.8.2+git, resolved by `tools/gnatprove`.

`./scripts/test.sh` passes 232 Ada core assertions and 67 integration scenario
checks.  The latter use disposable repositories and include complete raw
inventory and supported-hunk comparisons with the exact Git CLI authority,
all four comparison modes, copies/renames, pathspecs, binary and non-text
changes, non-UTF-8 names, lazy content access/staleness, a bare repository,
Git SHA-256 when available, and line correspondence, blame across a rename
and line-range history over one small history.

`./scripts/prove.sh` reports all 244 checks proved at Silver level.  The
proved checks break down as 75 in hunk parsing, 53 in raw record and slice
parsing, 24 in blame header parsing, 21 in validation/range/line-count
operations and 17 in line correspondence; the remainder are flow/package
checks.  There are no `pragma Assume` statements in the SPARK units.  The
exact assurance exclusions remain those in `proof-boundary.md`.

# BWT

SPARK reference implementations of the classical and bijective BWT, with all
three inverse laws in `BWT.Theorems` proved. Core code and ghost proofs are
in `src/`. `tests/` is ordinary Ada and uses
`../../tools/testing/testing.gpr`. `Common_Period` has a native SPARK
finite-word induction proof;
`make prove` checks the sources directly, without an external proof bridge.
All shipped Ada is in SPARK. [PROOF.md](PROOF.md) maps the proof.

`induced/` is a separate opt-in circular induced sorter. Its complete
`BWT.Is_Bijective_BWT` postcondition, safety checks and termination now prove
natively for both the byte and recursive integer sorters. The public encoders
in `src/` still use prefix doubling. The proof does not use the
Lean bridge.

`make prove-induced` first runs the core's `prove` target with `-U`, then
explicitly names every induced source, including unused helpers and both
alphabet instances. Keep that coverage: proving a caller does not discharge
its callees. `Keys` proves finite typed-LMS ordering and the strict periodic
order of names; `Expansion` transfers comparisons and proves the reduced
Lyndon factorization. [The proof map](induced/README.md#functional-proof)
connects these lemmas to the mutable passes, restoration and emission.

Validation (2026-12-01): the combined target proves all 10,944 core checks
and 15,458 induced checks under GNATprove FSF 16.1.0, with no assumptions,
justified checks, skipped proof/flow entities or checks left open. There are
22 ineffective-assignment flow warnings, recorded rather than suppressed.
Native tests pass 67,296 encodings and round trips, including five 4 MiB files;
executable-contract tests pass 73 cases. These are incremental source rechecks,
not from-scratch proof timings.

`make prove` must report zero unproved checks. It names the pinned prover and
treats unproved checks as errors. Keep `-U`, or uncalled ghost proof units
drop out of the run. The budget is 20 seconds, up from the 5 the proof was
developed under, because from scratch two checks need more than 5: an
assertion in `Classical_LF_Exact` and the `Locate_Rows` precondition in
`BWT.Locate`. They prove at 5 seconds only when replayed from saved sessions,
which are not committed. Still aim for 5: a check that needs longer is a
sign its lemma wants splitting (see the proof-engineering notes in PROOF.md).
A 2-second from-scratch run (`--timeout=2 -f`) is a quick way to find checks
near the edge.

Before changing code, know:

- The bijective table sorts with `Later_First` ties and the classical one with
  `Earlier_First`. The bijective proof needs exact LF, which only the later-first
  order gives. The classical order fixes which of several equal rows is
  `Primary`, so changing it changes classical output.
- `Bijective_Decode` first computes its visiting order (`Decode_Order`), then
  gathers letters. SPARK has no ghost parameters, so the order must be an
  ordinary result for its contract to reach the proofs.
- The bijective contracts live in `BWT.Bijective`. The public functions in `BWT`
  are thin wrappers, and the bijective laws are proved in `BWT`'s body.
- The encoders' functional specifications (`Is_Classical_BWT`,
  `Is_Bijective_BWT`) and the rotation vocabulary they use live in `BWT`'s
  spec: a parent's contracts cannot name its children. Lemmas about that
  vocabulary stay in `Rotations` and `Sorting`.
- Both encoders use `Doubling.Sorted_Positions`; `Rows_Of` supplies their
  ghost table for the existing uniqueness proofs. `Sorted_Rows` remains a
  materializing wrapper for clients that need a table. The
  selection-sorted tables (`Classical_Table` in `BWT`'s body,
  `Bijective.Table_Of`) are ghost now: they only define the specified rows.
  A change to an encoder's order must keep the hypotheses of the
  `*_Rows_Unique` lemmas, not match the selection sort.
- Ghost lemmas of the form `Get_*` extract one instance of an opaque
  predicate. They exist for proof speed, not logic.
- Doubling ranks are class heads, not dense: a rank is where its class's
  run starts in SA, minus one. `Slots` places elements by those runs, so a
  change that renumbers ranks breaks the round. Keep each random-access
  pass in its own loop; fusing them was several times slower. `Second_Keys`
  reduces the shift once per factor and reads two contiguous ranges.
  Sparse `Read_Keys` resolves addresses before gathering ranks when there
  are several factors; the single-factor path keeps its direct gather. The
  bijective encoder gathers from a byte array of preceding letters, not factor
  records.
- Sparse rounds (`Sparse_Double`) sort only the classes with several rows,
  under `Double`'s contract. They read every second key of the round before
  changing any rank. Updating ranks in place, as Larsson and Sadakane do,
  would mix horizons and break `Ranked`. The group sort moves elements by
  swaps only, which keeps `Permutation (SA)` cheap to prove. When to switch
  (a quarter of the rows unsettled) is tuning, not a proof obligation.
- Where the state at a loop's exit matters, put the invariants before an
  `exit when` rather than using `while`. The invariants then hold at the
  exit, instead of being re-derived through the body, which was the most
  common cause of checks near the time limit.
- The classical decoder packs an LF link and a letter into 32 bits, which
  holds only while `Max_Length` is 2**24.

Validation (2026-11-30): the native Fine–Wilf proof, encoder refinements and
the full project prove all 10,873 checks with GNATprove FSF 16.1.0, with no
assumptions, suppressed checks or skipped entities. Native tests pass 881,796
checks, executable-contract tests pass 2,349, and flow passes 276 checks. The
proof uses existing sessions, rechecked against the current sources. The
earlier from-scratch timing below predates this change.

Validation (2026-09-25, `Max_Length` = 2**24): `make prove` proves all 10,406
checks under the pinned GNATprove FSF 16.1.0 (Why3 1.8.2+git, CVC5 1.3.2,
Z3 4.15.4, Alt-Ergo 2.6.1); from scratch, with no saved sessions, it takes 16½ min at `-j16` (2026-09-28,
at `--timeout=20`, on an exported copy of the same sources). `Doubling` alone proves from scratch in 6 min at `-j16`,
and also at `--timeout=2`, except one precondition in `Next_Free`, which
needs 3 s.
Three checks need Alt-Ergo (see the Makefile). `BWT.Circular` (2026-09-25) proves from scratch at `--timeout=2`.
The development GNATprove 0.0w
was last checked at a bound of 1,024.
`make test` passes 881,791 checks in about 7 s, `make test-contracts` passes 2,344 (about 10 min: it executes the ghost proofs, and skips the locator), `make flow`
is clean and `make format-check` passes. GPRbuild Pro 27.0w.

`make bench` times a production build (`-gnatp`, no contracts). Never time
the `checks` build: its ghost checks dominate everything it runs. The bench
lifts the stack limit itself, and reads its `SOURCE` corpus from the
repository's tracked files (about 45 s in all). `make bench-corpora` times
the same build on public corpora, which `bench/fetch-corpora.sh` downloads
into `obj/corpora` on first use. Never commit them. It takes several
minutes at 4 MiB; `CORPORA_SIZES=1048576` is quicker.

The public suffix order compares bytes through the first document end,
using the end position to break ties. `Suffixes.Kasai` proves the carried
prefix lower bound and its exact value for consecutive predecessors. The
earlier suffix constructor reduced finite sorting to a marked Lyndon
factor and passed 27,090 checks with the core and induced projects.

The finite suffix sorter uses forward and backward induction queues.
It handles bytes, 16-bit collection symbols and recursive integer names
through the same generic. The classification records the LMS positions
and the four counts per letter. The partial scans mark fragment classes
in the sign of each position. Distinct names give the LMS order directly.
Ties go through sparse prefix doubling or a recursive reduced-text sort.

The queue proof relates each physical insertion to its destination rank
and the class of the last source written to that bucket. `Fast.Naming`
relates these marks to both representations of the reduced alphabet.
`Fast.Order.Reduce_Order` transfers reduced suffix order to LMS order.
`Fast.Restore_Model` connects the final induced writes to the full suffix
ranks. All witnesses and order comparisons used by these proofs are ghost.

On 2026-12-02, `make prove-induced JOBS=14` with GNATprove FSF 16.1.0
passed 37,306 checks, including 10,944 core checks. It covers all 114
induced source files and the byte, 16-bit and integer sorter instances.
The receipts record zero unproved or justified checks, zero pragma Assume
statements and zero entities with proof or flow analysis skipped.

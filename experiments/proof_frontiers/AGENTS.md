# Proof frontiers

The Count harness measures Ada/SPARK code extracted from fixed Git objects.
Keep the full-library test and isolated proof on the same Count body. Never
accept a caller-only proof. The `omit` control must still exercise Tally's
prefix equality. A new prover may legitimately discharge it.

Use `make test` for the harness and native checks, `make replay` for a fresh
measurement. Keep tool paths in local.mk and raw results outside Git.

`make search` varies the width and two bounds in Count. Each annotated
body must pass the same native tests. Share timings only after comparing
the generated code. A failed or incomplete run cannot enter a frontier.

`make cases` freezes the two bodies under `cases/` and their shared
specification from the working tree. Check the assertion and invariant
counts in `cases.py` after editing. Run `make format-check` with both
`BODY=baseline` and `BODY=alternative`.

`make arithmetic` generates the pairs from `arithmetic/steps.ad?`. Keep
the model and proof guidance identical within a pair. Only the edited
operation may leave an expected functional check open at the step limit.

`make forms` compares each edit with the same first-match implementation.
Keep the caller's indices in the public contract and test the last legal
window. Time flow and full proof in separate fresh directories. Use
`make -C tools/research time OPTIONS="--only forms"` from the root for
release timings.

`make guidance` screens invariant subsets and replays the successful ones
across releases. Keep the operation and helper coverage checks in
`guidance.py` independent of the candidate source. `make scans` focuses on
the byte Reverse_Find overload and ASCII_Prefix. Keep the guard around
`Stop + 1` in `scans.py` for windows ending at Positive'Last. The native-only
Probe_Test and Prefix_Test wrappers expose May_Match and ASCII_Prefix.
Check the driver with
`../../tools/gnatformat --check bench_guidance.adb`. Refresh `guidance.html`
from a fresh serial confirmation run. Its embedded data doubles as the
published example and gets replaced in each replay's output.

`make utf8-search` varies only the invariants in Is_UTF8, Valid_Block,
Search and the scalar alternatives. Keep the earlier scan helpers frozen
and include them in proof costs. Check both search overloads separately
by entity in `text_cases.py`. Format the public operation driver with
`../../tools/gnatformat --check bench_text.adb`.

# sequence_diff

Run `make prove` after changing a generic. The units in `examples/` opt into
SPARK at the instantiation site. Check their per-unit entries in the proof
summary when adding a new generic body. The project treats unproved checks
and proof warnings as errors.

The ghost grid recurrence is shared by the reference and optimized routines.
Keep the independent differential oracles and path replay in `tests/`.
Use the project Makefile for the pinned prover and formatter.

Exact Myers and budgeted Myers have separate contracts. The latter guarantees
roundtrip in every case and shortestness when its certificate is accepted.
Completeness of that legacy certification step within budget has differential
coverage. The exact engine proves shortestness for every supported input.

The readable methods commit to a recursive anchor policy. Review changes to
tie-breaking against the policy oracle and the Git placement comparisons.

For changes to the correspondence model or the insertion/deletion grid,
keep the manual mapping in `lean/README.md` current and run `make test-bridge`.
The bridge proves the interpretation of the cut minimum in Lean. The SPARK
contract itself must still prove both directions for every flag.

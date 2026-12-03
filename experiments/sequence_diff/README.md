# Generic sequence comparison in SPARK

Instantiate `Sequence_Diffs` with a definite element type and an element value
for initializing spare script slots. Matching uses Ada equality. No ordering,
hash, or numeric encoding is required. The character proof instance and the
natural line-ID instance in [spark_diff](../../apps/spark_diff/) both exercise
the same generic body.

`Diff` is budgeted Myers. It writes a complete script into a caller-owned
buffer and returns the used length. `Apply` reconstructs the target.
`Minimal` certifies shortestness against every valid competitor. The
[certificate argument](../../apps/spark_diff/docs/minimality.md) describes
the bounded search and fallback.

Run `make build`, `make test`, and `make prove` from this directory. The proof
target analyzes the concrete character instance with arbitrary sequence values
and lengths satisfying the API preconditions.

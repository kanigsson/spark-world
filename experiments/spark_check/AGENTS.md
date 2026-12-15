# spark-check

[PLAN.md](PLAN.md) defines the experiment. Keep package-specific knowledge
in examples, Ada contracts and environment adapters. Never mutate the
selected checkout for a negative test. Keep the older
[crash extractor](../../apps/spark_bmc/examples/extract.py) independent.

- `make flow prove` checks the SPARK interpreter, decoder and encoder.
  The default Rings and Arena examples prove too. Finite deliberately
  contains failing and unsupported operations for differential tests.
- `cli/engine.adb` uses ordinary Ada for the text protocol. Python owns
  trusted project loading, extraction, symbolic lowering, external
  relations, serialization and build orchestration. Preserve the distinction
  between correctness for the lowered model and replay against Ada.
- `make test` needs Libadalang in CHECK_PYTHON. Keep the mutation counts,
  independent queue BFS, disabled-call tests and compiled Ada comparisons.
  After changing persistence also run `make -C ../../apps/spark_bmc test-crash`.
- `make bench` writes obj/bench.csv. Remeasure after changing the encoding.
  An exhausted limit, unsupported construct or mismatch must never produce
  a successful safety result.

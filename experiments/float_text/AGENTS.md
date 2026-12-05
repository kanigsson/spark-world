Keep the numerical code and its model in SPARK. Only the four bit casts in
Float_Text.Native have SPARK_Mode => Off bodies. Their encoding contracts
are trusted. Keep the native string wrappers in SPARK.
The generated float_text-powers.adb comes from tools/powers.py. Regenerate,
format and check all table inequalities after changing the cached representation.

Run make test-contracts as well as make prove. GNAT's executable Big_Integer
has a capacity limit. Bounds mentioned in checked contracts must fit the
runtime even when a much looser mathematical bound would prove.

Keep exact decimal midpoint probes and the source-width C++ formatting
oracle independent of the conversion code. See README.md for the numerical
contracts and end-to-end validation boundary.

The public round-trip theorem covers every finite binary32 and binary64
encoding. Put matching `coqc` and `coqtop` on PATH for `make prove` (tested
with Coq 8.11.2). Edit the checked-in Coq modules and proof fragments under
`coq/`. The proof driver fills and replays Why3's generated files.
Keep `make roundtrip-model` as an independent check of the rational geometry.

Run `make prove-tenth` for changes to the tenth row or its ghost client.
Why3 generates the word theorem from SPARK. Edit `coq/word_theorem.proof`
for its Coq proof and the two .v modules for the integer mathematics.

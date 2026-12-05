Keep the numerical code and its model in SPARK. The only SPARK_Mode => Off
body is Float_Text.Native, which reinterprets host floating-point bits.
The generated float_text-powers.adb comes from tools/powers.py. Regenerate,
format and check all table inequalities after changing the cached representation.

Run make test-contracts as well as make prove. GNAT's executable Big_Integer
has a capacity limit. Bounds mentioned in checked contracts must fit the
runtime even when a much looser mathematical bound would prove.

Keep exact decimal midpoint probes and the source-width C++ formatting
oracle independent of the conversion code. See README.md for the numerical
contracts and end-to-end validation boundary.

The public round-trip contract is conditional on `Numerical_Recovery`.
The cache and formatter interval have Coq proofs attached to the Ada VCs.
The remaining obligations are decimal order and parser cell membership. Keep
`make roundtrip-model` as an independent check of the rational geometry.

Run `make prove-tenth` for changes to the tenth row or its ghost client.
Why3 generates the word theorem from SPARK. Edit `coq/word_theorem.proof`
for its Coq proof and the two .v modules for the integer mathematics.

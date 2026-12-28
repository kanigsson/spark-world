# spark_patterns

The two public packages live side by side with the installed runtime. Keep
the optional GNAT renamings out of the library source path. The comparison
tests must link to the original engine as well as the SPARK replacement.

The regular and glob dialects match a whole string. Regpat selects an
ordered result and retains captures. Do not erase preference in that path.
Keep grammar, proof and differential tests in step. Preserve declared Ada
exceptions at the public boundary and test them with assertions enabled.

GNATprove uses the public contracts of SPARKlib. The singleton formal
vector in Regexp_Objects owns a variable-sized table. Pattern_Output
declares the only C import, the output byte operation for Dump. Keep
implicit-check suppression limited to the opt-in benchmark profile.

After changing semantics or the state representation, run `make
test-bridge` and review the correspondence in both Lean READMEs. Replay
is test-only. No prover consumes its results. Regexp also exports its
token-level model on every Lean build. Keep the native model independent.
Select declarations in `lean/check.py`. Keep engine-specific code out of
`lean/spark.py`, `lean/export.py` and `lean/positions/Ada.lean`. Review
these files and run `make test-export` when changing the exporter.

`make differential` uses the installed runtime as an additional comparator.
A disagreement with the independent oracle fails the test. GNAT-only
differences are reported separately, including known failures of the
installed version.

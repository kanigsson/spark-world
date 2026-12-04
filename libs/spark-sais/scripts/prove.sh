#!/bin/sh
set -eu
cd "$(dirname "$0")/.."

# Check all source units, including ghost-only packages. Alt-Ergo handles
# several periodic-word lemmas, and the cycle-order proof needs the longer
# timeout on FSF 16.2.
exec alr -C verification exec -- gnatprove -P "$PWD/spark_sais.gpr" -U \
    --level=2 --timeout=20 --prover=cvc5,z3,altergo \
    --counterexamples=off -j"${JOBS:-8}"

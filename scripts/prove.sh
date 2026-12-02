#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/.."
project="$PWD/suffixes.gpr"
jobs=${JOBS:-8}

# The core needs Alt-Ergo and a longer timeout on its periodic-word lemmas.
# Name every unit, including generic instances and proof-only packages.
prove() {
    timeout=$1
    provers=$2
    shift 2
    local sources=("$@")
    alr -C verification exec -- gnatprove -P "$project" -u "${sources[@]##*/}" \
        --level=2 --timeout="$timeout" --prover="$provers" \
        --counterexamples=off -j"$jobs"
}

prove 20 cvc5,z3,altergo src/core/*.ads src/core/*.adb
prove 5 cvc5,z3 src/*.ads src/induced/*.ads src/induced/*.adb

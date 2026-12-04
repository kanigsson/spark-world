#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
gprbuild -p -P tests/tests.gpr -j"${JOBS:-4}"
for main in test_suffixes test_bwt test_induced; do
    "bin/no/$main"
done

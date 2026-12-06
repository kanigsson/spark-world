#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
contracts=no
if [ "${1:-}" = "--contracts" ]; then
    contracts=yes
fi
gprbuild -p -P tests/tests.gpr -XSUFFIXES_CONTRACTS="$contracts" -j"${JOBS:-4}"
for main in test_suffixes test_bwt test_induced; do
    "bin/$contracts/$main" "$@"
done
if [ "$contracts" = no ]; then
    # Only the byte-sorter's fixed tables and call frames belong on the stack.
    # Some hosts do not expose a POSIX stack-limit control.
    (ulimit -s 1024 2>/dev/null || true; bin/no/test_workspace)
fi

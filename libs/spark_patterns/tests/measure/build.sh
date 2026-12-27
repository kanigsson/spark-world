#!/bin/sh
# x86-64 Linux only. Link wrappers around the runtime call sites too.
set -eu
cd "$(dirname "$0")/../.."
dir="obj/${PATTERNS_BUILD:-release}-storage"
mkdir -p "$dir"
gcc -O2 -c ../../tools/testing/measure/stack_probe.c -o "$dir/stack_probe.o"
gcc -O2 -c ../../tools/testing/measure/stack_switch.S -o "$dir/stack_switch.o"
"${GPRBUILD:-gprbuild}" -p -P storage.gpr -j"${JOBS:-4}" -largs \
    "$PWD/$dir/stack_probe.o" "$PWD/$dir/stack_switch.o" \
    -Wl,--wrap=malloc,--wrap=free,--wrap=calloc,--wrap=realloc,--wrap=system__secondary_stack__ss_allocate

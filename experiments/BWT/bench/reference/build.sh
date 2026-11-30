#!/bin/sh
# Run from experiments/BWT. Dependencies and binaries stay in ignored obj/.
set -eu
mkdir -p obj/reference
# Fixed source revisions keep comparisons reproducible across reruns.
sais_revision=9dfb327003f4fd62a649ff31e5538e7f7b734cba
bbwt_revision=4f7af7632c48aa0c5d68876eec3d6299e66dfaa4
[ -d obj/reference/libsais ] || git clone https://github.com/IlyaGrebnov/libsais.git obj/reference/libsais
[ -d obj/reference/bbwt ] || git clone https://github.com/mmpiatkowski/bbwt.git obj/reference/bbwt
git -C obj/reference/libsais checkout --detach "$sais_revision"
git -C obj/reference/bbwt checkout --detach "$bbwt_revision"
if [ ! -d obj/reference/bzip2-1.0.8 ]; then
    curl -fsSL https://sourceware.org/pub/bzip2/bzip2-1.0.8.tar.gz -o obj/reference/bzip2.tar.gz
    tar -xzf obj/reference/bzip2.tar.gz -C obj/reference
fi
${CC:-gcc} -O3 -fopenmp -DLIBSAIS_OPENMP -Iobj/reference/libsais/include -c obj/reference/libsais/src/libsais.c -o obj/reference/libsais.o
${CC:-gcc} -O3 -Iobj/reference/bzip2-1.0.8 -c obj/reference/bzip2-1.0.8/blocksort.c -o obj/reference/blocksort.o
${CXX:-g++} -O3 -std=c++17 -fopenmp -DLIBSAIS_OPENMP -Iobj/reference/libsais/include -Iobj/reference/bzip2-1.0.8 -Iobj/reference/bbwt/include bench/reference/ref.cpp obj/reference/libsais.o obj/reference/blocksort.o -o obj/reference/ref
${GPRBUILD:-gprbuild} -p -P reference.gpr -XBWT_BUILD=bench -j${JOBS:-4}
git -C obj/reference/libsais rev-parse HEAD
git -C obj/reference/bbwt rev-parse HEAD

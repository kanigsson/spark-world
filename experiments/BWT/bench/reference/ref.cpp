// ref OP IN OUT REPS [THREADS]: times reference BWT constructions, best of REPS.
// Ops: bz      bzip2 blocksort (cyclic rotations), OUT = prim(4B LE, 1-based) + column
//      sais    libsais_bwt on S (end-marker BWT; different output, same workload)
//      saisss  libsais suffix array of S.S, filtered -> cyclic BWT (== ours for primitive S)
//      bbwt    Bannai et al. linear-time bijective BWT
//      unbwt   libsais_unbwt of sais output (decoder reference)
//      unbbwt  bbwt inverse
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cstdint>
#include <string>
#include <vector>
#include "bbwt.hpp"
extern "C" {
#include "libsais.h"
#include "bzlib_private.h"
void BZ2_bz__AssertH__fail(int e) { fprintf(stderr, "bzip2 assert %d\n", e); exit(3); }
}
using namespace std;
static vector<uint8_t> rd(const char* n) {
  FILE* f = fopen(n, "rb"); fseek(f, 0, SEEK_END); long s = ftell(f); rewind(f);
  vector<uint8_t> v(s); if (fread(v.data(), 1, s, f) != (size_t)s) exit(2); fclose(f); return v; }
static void wr(const char* n, const uint8_t* d, size_t len, long prim) {
  FILE* f = fopen(n, "wb");
  if (prim >= 0) { uint8_t p[4] = {uint8_t(prim), uint8_t(prim >> 8), uint8_t(prim >> 16), uint8_t(prim >> 24)}; fwrite(p, 1, 4, f); }
  fwrite(d, 1, len, f); fclose(f); }
int main(int argc, char** argv) {
  string op = argv[1]; auto in = rd(argv[2]); int reps = atoi(argv[4]);
  int threads = argc > 5 ? atoi(argv[5]) : 1;
  int32_t n = in.size(); double best = 1e30;
  vector<uint8_t> out(n + 16); long prim = -1;
  for (int r = 0; r < reps; r++) {
    auto t0 = chrono::steady_clock::now();
    if (op == "bz") {
      EState s; memset(&s, 0, sizeof s);
      s.arr1 = (UInt32*)malloc(n * sizeof(UInt32));
      s.arr2 = (UInt32*)malloc((n + BZ_N_OVERSHOOT) * sizeof(UInt32));
      s.ftab = (UInt32*)malloc(65537 * sizeof(UInt32));
      s.block = (UChar*)s.arr2; s.ptr = s.arr1; s.nblock = n; s.workFactor = 30; s.verbosity = 0;
      memcpy(s.block, in.data(), n);
      BZ2_blockSort(&s);
      for (int i = 0; i < n; i++) { int j = s.ptr[i]; out[i] = in[j == 0 ? n - 1 : j - 1]; }
      prim = s.origPtr + 1;
      free(s.arr1); free(s.arr2); free(s.ftab);
    } else if (op == "sais") {
      vector<int32_t> A(n);
      prim = threads > 1 ? libsais_bwt_omp(in.data(), out.data(), A.data(), n, 0, nullptr, threads)
                         : libsais_bwt(in.data(), out.data(), A.data(), n, 0, nullptr);
    } else if (op == "saisss") {
      vector<uint8_t> ss(2 * (size_t)n); memcpy(ss.data(), in.data(), n); memcpy(ss.data() + n, in.data(), n);
      vector<int32_t> A(2 * (size_t)n);
      if (threads > 1) libsais_omp(ss.data(), A.data(), 2 * n, 0, nullptr, threads);
      else libsais(ss.data(), A.data(), 2 * n, 0, nullptr);
      int32_t k = 0;
      for (int32_t i = 0; i < 2 * n; i++) { int32_t j = A[i]; if (j < n) { if (j == 0) prim = k + 1; out[k++] = in[j == 0 ? n - 1 : j - 1]; } }
    } else if (op == "bbwt") {
      vector<int32_t> csa(n);
      bbwt<uint8_t, int32_t>(in.data(), out.data(), csa.data(), n, 256);
    } else if (op == "unbwt") {
      vector<int32_t> A(n + 1); int32_t p; memcpy(&p, in.data(), 4);
      libsais_unbwt(in.data() + 4, out.data(), A.data(), n - 4, nullptr, p);
    } else if (op == "unbbwt") {
      unbbwt<uint8_t, int32_t>(in.data(), out.data(), n, 256);
    }
    double t = chrono::duration<double>(chrono::steady_clock::now() - t0).count();
    if (t < best) best = t;
  }
  size_t olen = op == "unbwt" ? n - 4 : n;
  wr(argv[3], out.data(), olen, prim);
  printf("%.6f\n", best);
}

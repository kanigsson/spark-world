include ../../tools/project.mk
GNATPROVE ?= $(FSF_PROVE)
PROOF_FLAGS = -P simd_unicode.gpr -j$(JOBS) --checks-as-errors=on

.PHONY: build test test-contracts prove flow
build:
	$(GPRBUILD) -p -P simd_unicode.gpr -j$(JOBS)
test:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS)
	./obj/tests-native/unicode_tests
test-contracts:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS) -XMODE=contracts
	./obj/tests-contracts/round_trip_tests
	./obj/tests-contracts/unicode_tests
# The prover checks the SPARK code with its native vector bindings.
prove:
	$(GNATPROVE) $(PROOF_FLAGS) --level=2 --report=fail
flow:
	$(GNATPROVE) $(PROOF_FLAGS) --mode=flow

# Use a simdutf source release for both the library and the paper's
# u8u16 competitor. The latter contains C++ despite the .c suffix.
SIMDUTF ?=
ICU_CFLAGS ?= $(shell pkg-config --cflags icu-uc)
ICU_LIBS ?= $(shell pkg-config --libs icu-uc)
# Keep all three x86 host-compatible implementations in a native build.
FLAGS = -std=c++17 -O3 -march=native -I$(SIMDUTF)/include \
  -DSIMDUTF_IMPLEMENTATION_WESTMERE=1 -DSIMDUTF_IMPLEMENTATION_FALLBACK=1
U8U16 = $(SIMDUTF)/benchmarks/competition/u8u16

.PHONY: bench bench-build
bench-build:
	@test -f "$(U8U16)/libu8u16_LE.c" || { echo "Set SIMDUTF to the simdutf source tree"; exit 1; }
	mkdir -p obj/bench
	$(CXX) $(FLAGS) -I$(SIMDUTF)/src -c $(SIMDUTF)/src/simdutf.cpp -o obj/bench/simdutf.o
	$(CXX) $(FLAGS) -I$(U8U16) -c bench/u8u16.cpp -o obj/bench/u8u16.o
	$(CXX) $(FLAGS) $(ICU_CFLAGS) -c bench/compare.cpp -o obj/bench/compare.o
	# Force relinking because the three external objects are outside GPR.
	$(GPRBUILD) -p -f -P benchmark.gpr -j$(JOBS) -XMODE=native -largs \
	  $(addprefix $(CURDIR)/obj/bench/,compare.o simdutf.o u8u16.o) $(ICU_LIBS) -lstdc++
bench: bench-build
	./obj/bench/run_bench

include ../../tools/project.mk
GNATPROVE ?= $(FSF_PROVE)
# Slice equality across distinct bounds can exceed the level 2 timeout
# when proving the paths and streaming units together.
PROOF_FLAGS = -P fast_strings.gpr -j$(JOBS) --checks-as-errors=on --timeout=12

# JOBS=0 lets the build tool select parallelism. Always run at least one
# Unicode test process, even then.
UNICODE_WORKERS ?= $(if $(filter 0,$(JOBS)),4,$(JOBS))

.PHONY: build test test-contracts test-native prove flow bench
build:
	$(GPRBUILD) -p -P fast_strings.gpr -j$(JOBS)
test:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS)
	./obj/tests-normal/string_tests
	./obj/tests-normal/byte_tests
	./obj/tests-normal/transform_tests
	@if test -x ./obj/tests-normal/simd_tests; then ./obj/tests-normal/simd_tests; fi
	./obj/tests-normal/unicode_tests
test-contracts:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS) -XMODE=contracts
	./obj/tests-contracts/string_tests
	./obj/tests-contracts/byte_tests
	./obj/tests-contracts/transform_tests
	@if test -x ./obj/tests-contracts/simd_tests; then ./obj/tests-contracts/simd_tests; fi
	./obj/tests-contracts/round_trip_tests
	seq 1 $(UNICODE_WORKERS) | xargs -n 1 -P $(UNICODE_WORKERS) ./obj/tests-contracts/unicode_tests $(UNICODE_WORKERS)
test-native:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS) -XMODE=native
	./obj/tests-native/string_tests
	./obj/tests-native/byte_tests
	./obj/tests-native/transform_tests
	@if test -x ./obj/tests-native/simd_tests; then ./obj/tests-native/simd_tests; fi
	./obj/tests-native/unicode_tests
# Use separate build directories when checking the architecture-independent
# implementation on an x86 machine, including the same conversion tests.
.PHONY: test-portable prove-portable
test-portable:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS) --subdirs=portable -XFAST_STRINGS_BACKEND=portable
	./obj/tests-normal/portable/string_tests
	./obj/tests-normal/portable/byte_tests
	./obj/tests-normal/portable/transform_tests
	./obj/tests-normal/portable/unicode_tests
prove-portable:
	$(GNATPROVE) $(PROOF_FLAGS) -XFAST_STRINGS_BACKEND=portable --level=2

prove:
	$(GNATPROVE) $(PROOF_FLAGS) --level=2 --report=statistics
flow:
	$(GNATPROVE) $(PROOF_FLAGS) --mode=flow

# Compile the same SPARK source with and without GCC vectorization.
# Both runs use the same optimized C baseline.
bench:
	$(GPRBUILD) -p -P benchmark.gpr -j$(JOBS) -XMODE=scalar
	$(GPRBUILD) -p -P benchmark.gpr -j$(JOBS) -XMODE=native
	./obj/bench-scalar/string_bench
	./obj/bench-native/string_bench

# The optional runtime is a benchmark dependency only. Keep its native
# objects out of the external checkout (STD_OBJECT_ROOT needs a trailing /).
STD_PROJECT ?= std.gpr
.PHONY: bench-std
bench-std:
	$(GPRBUILD) -p -P benchmark.gpr -j$(JOBS) -XMODE=native library_bench.adb \
	  --implicit-with=$(STD_PROJECT) -XSTD_BUILD_MODE=PROD \
	  -XSTD_OBJECT_ROOT=$(CURDIR)/obj/runtime/ \
	  -cargs:C -O3 -march=native -cargs:C++ -O3 -march=native
	./obj/bench-native/library_bench

# Use a simdutf source release for both the library and the paper's
# u8u16 competitor. The latter contains C++ despite the .c suffix.
SIMDUTF ?=
ICU_CFLAGS ?= $(shell pkg-config --cflags icu-uc)
ICU_LIBS ?= $(shell pkg-config --libs icu-uc)
# Keep all three x86 host-compatible implementations in a native build.
UNICODE_CXXFLAGS = -std=c++17 -O3 -march=native -I$(SIMDUTF)/include \
  -DSIMDUTF_IMPLEMENTATION_WESTMERE=1 -DSIMDUTF_IMPLEMENTATION_FALLBACK=1
U8U16 = $(SIMDUTF)/benchmarks/competition/u8u16

.PHONY: bench-unicode bench-unicode-build
bench-unicode-build:
	@test -f "$(U8U16)/libu8u16_LE.c" || { echo "Set SIMDUTF to the simdutf source tree"; exit 1; }
	mkdir -p obj/bench-unicode
	$(CXX) $(UNICODE_CXXFLAGS) -I$(SIMDUTF)/src -c $(SIMDUTF)/src/simdutf.cpp -o obj/bench-unicode/simdutf.o
	$(CXX) $(UNICODE_CXXFLAGS) -I$(U8U16) -c bench/unicode/u8u16.cpp -o obj/bench-unicode/u8u16.o
	$(CXX) $(UNICODE_CXXFLAGS) $(ICU_CFLAGS) -c bench/unicode/compare.cpp -o obj/bench-unicode/compare.o
	# Force relinking because the three external objects are outside GPR.
	$(GPRBUILD) -p -f -P unicode_benchmark.gpr -j$(JOBS) -XMODE=native -largs \
	  $(addprefix $(CURDIR)/obj/bench-unicode/,compare.o simdutf.o u8u16.o) $(ICU_LIBS) -lstdc++
bench-unicode: bench-unicode-build
	./obj/bench-unicode/run_bench

# Pinned checks for the byte tables and their consumers.
BYTE_UNITS := fast_strings-maps.adb fast_strings-caseless.adb
.PHONY: test-bytes prove-bytes
test-bytes: check-fsf-compiler
	$(GPRBUILD) -p -P tests.gpr --subdirs=fsf -XMODE=contracts -j$(JOBS) byte_tests.adb
	obj/tests-contracts/fsf/byte_tests
prove-bytes:
	$(FSF_PROVE) $(PROOF_FLAGS) --subdirs=fsf -u $(BYTE_UNITS) --level=2

# Separate proof results from other selections of Fast_Strings units.
TRANSFORM_UNITS := fast_strings-buffers.adb fast_strings-paths.adb fast_strings-rewriting.adb
.PHONY: prove-transform test-transform
prove-transform:
	$(FSF_PROVE) $(PROOF_FLAGS) --subdirs=transform -u $(TRANSFORM_UNITS) --level=2
test-transform: check-fsf-compiler
	$(GPRBUILD) -p -P tests.gpr --subdirs=fsf -XMODE=contracts -j$(JOBS) transform_tests.adb
	obj/tests-contracts/fsf/transform_tests

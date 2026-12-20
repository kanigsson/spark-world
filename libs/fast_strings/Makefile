include ../../tools/project.mk
GNATPROVE ?= $(SPARK_WORLD_PROVE)
# Slice equality across distinct bounds can exceed the level 2 timeout
# when proving the paths and streaming units together.
PROOF_FLAGS = -P fast_strings.gpr -j$(JOBS) --checks-as-errors=on --timeout=12

.PHONY: build test test-contracts test-native prove flow bench
build:
	$(GPRBUILD) -p -P fast_strings.gpr -j$(JOBS)
test:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS)
	./obj/tests-normal/string_tests
	./obj/tests-normal/byte_tests
	./obj/tests-normal/transform_tests
test-contracts:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS) -XMODE=contracts
	./obj/tests-contracts/string_tests
	./obj/tests-contracts/byte_tests
	./obj/tests-contracts/transform_tests
test-native:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS) -XMODE=native
	./obj/tests-native/string_tests
	./obj/tests-native/byte_tests
	./obj/tests-native/transform_tests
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

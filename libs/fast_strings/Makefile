include ../../tools/project.mk
GNATPROVE ?= $(SPARK_WORLD_PROVE)
PROOF_FLAGS = -P fast_strings.gpr -j$(JOBS) --checks-as-errors=on

.PHONY: build test test-contracts test-native prove flow bench
build:
	$(GPRBUILD) -p -P fast_strings.gpr -j$(JOBS)
test:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS)
	./obj/tests-normal/string_tests
test-contracts:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS) -XMODE=contracts
	./obj/tests-contracts/string_tests
test-native:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS) -XMODE=native
	./obj/tests-native/string_tests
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

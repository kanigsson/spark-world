include ../../tools/project.mk
GNATPROVE ?= $(FSF_PROVE)
PROOF_FLAGS = -P spark_simd.gpr -j$(JOBS) --checks-as-errors=on

.PHONY: build test test-contracts flow prove
build:
	$(GPRBUILD) -p -P spark_simd.gpr -j$(JOBS)
test:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS)
	./obj/tests-normal/simd_tests
test-contracts:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS) -XMODE=contracts
	./obj/tests-contracts/simd_tests
flow:
	$(GNATPROVE) $(PROOF_FLAGS) --mode=flow
prove:
	$(GNATPROVE) $(PROOF_FLAGS) --level=2 --report=statistics

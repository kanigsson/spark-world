include ../../tools/project.mk
# The full recovery contracts are checked with the repository's pinned prover.
GNATPROVE ?= $(SPARK_WORLD_PROVE)
PROOF_FLAGS = -P reed_solomon.gpr -j$(JOBS) --checks-as-errors=on
.PHONY: build test test-contracts prove flow
build:
	$(GPRBUILD) -p -P reed_solomon.gpr -j$(JOBS)
test:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS)
	./obj/tests-normal/recovery_tests
test-contracts:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS) -XMODE=contracts
	./obj/tests-contracts/recovery_tests
prove:
	$(GNATPROVE) $(PROOF_FLAGS) --level=2 --prover=z3,cvc5 --timeout=15 --report=statistics
flow:
	$(GNATPROVE) $(PROOF_FLAGS) --mode=flow

include ../../tools/project.mk
GNATPROVE ?= $(SPARK_WORLD_PROVE)
PROOF_FLAGS = -P spark_sat.gpr -j$(JOBS) --checks-as-errors=on

.PHONY: build test test-contracts prove flow
build:
	$(GPRBUILD) -p -P spark_sat.gpr -j$(JOBS)
test:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS)
	./obj/tests-normal/sat_tests
test-contracts:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS) -XMODE=contracts
	./obj/tests-contracts/sat_tests --small
prove:
	$(GNATPROVE) $(PROOF_FLAGS) --level=2 --prover=z3,cvc5 --timeout=5 --report=statistics
flow:
	$(GNATPROVE) $(PROOF_FLAGS) --mode=flow

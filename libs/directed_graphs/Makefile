include ../../tools/project.mk
GNATPROVE ?= $(SPARK_WORLD_PROVE)
PROOF_FLAGS = -P directed_graphs.gpr -j$(JOBS) --checks-as-errors=on

.PHONY: build test test-contracts prove flow
build:
	$(GPRBUILD) -p -P directed_graphs.gpr -j$(JOBS)
test:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS)
	./obj/tests-normal/graph_tests
test-contracts:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS) -XMODE=contracts
	./obj/tests-contracts/graph_tests --small
prove:
	$(GNATPROVE) $(PROOF_FLAGS) --level=2 --prover=z3,cvc5 --timeout=15 --report=statistics
flow:
	$(GNATPROVE) $(PROOF_FLAGS) --mode=flow

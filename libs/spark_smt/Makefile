include ../../tools/project.mk
GNATPROVE ?= $(SPARK_WORLD_PROVE)
PROOF_FLAGS = -P spark_smt.gpr --no-subprojects -j$(JOBS) --checks-as-errors=on
TESTS = gate_tests cycle_tests idl_tests euf_tests idl_solver_tests euf_solver_tests

.PHONY: build test test-contracts prove flow
build:
	$(GPRBUILD) -p -P spark_smt.gpr -j$(JOBS)
test:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS)
	@set -e; for t in $(TESTS); do ./obj/tests-normal/$$t; done
test-contracts:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS) -XMODE=contracts
	@set -e; for t in $(TESTS); do ./obj/tests-contracts/$$t --small; done
# The SAT library has its own proof target.
prove:
	$(GNATPROVE) $(PROOF_FLAGS) --level=2 --prover=z3,cvc5 --timeout=5
flow:
	$(GNATPROVE) $(PROOF_FLAGS) --mode=flow

include ../../tools/project.mk
# The patch round-trip contracts are checked with the repository's pinned prover.
GNATPROVE ?= $(SPARK_WORLD_PROVE)
# Keep client receipts separate from spark-sais's independent proof project.
PROOF_FLAGS = -P vcdiff.gpr --subdirs=vcdiff-verification --no-subprojects -j$(JOBS) --checks-as-errors=on
.PHONY: build test test-contracts prove flow
build:
	$(GPRBUILD) -p -P vcdiff.gpr -j$(JOBS)
test:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS)
	./obj/tests-normal/vcdiff_tests
test-contracts:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS) -XMODE=contracts
	./obj/tests-contracts/vcdiff_tests
prove:
	$(GNATPROVE) $(PROOF_FLAGS) --level=2 --prover=cvc5,z3,altergo --counterexamples=off --timeout=15 --report=statistics
flow:
	$(GNATPROVE) $(PROOF_FLAGS) --mode=flow
.PHONY: interop bench
interop: test
	python3 tests/interop.py
bench: test
	python3 tests/bench.py

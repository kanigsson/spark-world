include ../../tools/project.mk
GNATPROVE ?= $(SPARK_WORLD_PROVE)
# Prove both library units and the transaction client together. The test
# driver and its C linker wrappers only exercise the external I/O boundary.
PROOF_FLAGS = -P tests.gpr -u b_plus_trees.adb b_plus_trees-files.adb pair_client.adb -j$(JOBS) --checks-as-errors=on

.PHONY: build test test-contracts prove flow
build:
	$(GPRBUILD) -p -P persistent_btree.gpr -j$(JOBS)
test:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS)
	python3 tests/test_tree.py normal
test-contracts:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS) -XMODE=contracts
	python3 tests/test_tree.py contracts
prove:
	$(GNATPROVE) $(PROOF_FLAGS) --level=2 --prover=z3,cvc5 --timeout=8 --report=statistics
flow:
	$(GNATPROVE) $(PROOF_FLAGS) --mode=flow

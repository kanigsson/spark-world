include ../../tools/project.mk

GNATPROVE ?= $(SPARK_WORLD_PROVE)
PROOF = -P instances.gpr -j$(JOBS)

.PHONY: build test test-contracts prove flow
build:
	$(GPRBUILD) -p -P instances.gpr -j$(JOBS)
test: build
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS)
	bin/test_comparisons
	$(MAKE) -C ../../apps/spark_diff test
test-contracts:
	$(GPRBUILD) -p -P tests.gpr -XDIFF_BUILD=checks --subdirs=checks -j$(JOBS) test_comparisons.adb
	bin/checks/test_comparisons
prove:
	$(GNATPROVE) $(PROOF) --level=2 --timeout=20 --prover=cvc5,z3 --counterexamples=off
flow:
	$(GNATPROVE) $(PROOF) --mode=flow

PYTHON ?= python3
.PHONY: differential
differential:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS)
	$(PYTHON) tests/differential.py
	$(PYTHON) tests/alignments.py
	$(PYTHON) tests/readable.py

.PHONY: bench bench-oracles
bench:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS)
	$(PYTHON) tests/bench.py
bench-oracles:
	$(PYTHON) tests/bench_oracles.py

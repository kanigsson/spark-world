include ../../tools/project.mk

GNATPROVE ?= $(SPARK_WORLD_PROVE)
PROOF = -P instances.gpr -j$(JOBS)

.PHONY: build test prove flow
build:
	$(GPRBUILD) -p -P instances.gpr -j$(JOBS)
test: build
	$(MAKE) -C ../../apps/spark_diff test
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

.PHONY: bench
bench:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS)
	$(PYTHON) tests/bench.py

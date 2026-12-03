include ../../tools/project.mk

GNATPROVE ?= $(SPARK_WORLD_PROVE)
PROOF = -P geometry.gpr -j$(JOBS)

.PHONY: build flow prove
build:
	$(GPRBUILD) -p -P geometry.gpr -j$(JOBS)
flow:
	$(GNATPROVE) $(PROOF) --mode=flow
prove:
	$(GNATPROVE) $(PROOF) --level=2 --timeout=15 --prover=cvc5,z3 --counterexamples=off

.PHONY: test test-contracts
test: build
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS)
	python3 tests/kernel.py
	python3 tests/pairs.py
	python3 tests/hulls.py
	python3 tests/meshes.py
	python3 tests/intersections.py
test-contracts:
	$(MAKE) test GPRBUILD="$(GPRBUILD) -XGEOMETRY_BUILD=checks"

PYTHON ?= python3
.PHONY: differential
differential: test
	$(PYTHON) tests/polygons.py
	$(PYTHON) tests/kernel_oracle.py
	$(PYTHON) tests/pairs.py --scipy
	$(PYTHON) tests/hulls.py --geos
	$(PYTHON) tests/meshes.py --external
	$(PYTHON) tests/intersections.py --geos

.PHONY: bench
bench:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS)
	$(PYTHON) tests/bench.py

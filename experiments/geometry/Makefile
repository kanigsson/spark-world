include ../../tools/project.mk

PYTHON ?= python3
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
	$(PYTHON) tests/kernel.py
	$(PYTHON) tests/pairs.py
	$(PYTHON) tests/hulls.py
	$(PYTHON) tests/meshes.py
	$(PYTHON) tests/intersections.py
test-contracts:
	# Exhaustive ghost quantifiers are executed on small adversarial cases here.
	$(GPRBUILD) -p -P tests.gpr -XGEOMETRY_BUILD=checks --subdirs=checks -j$(JOBS) review_contracts.adb envelope_contracts.adb
	bin/checks/review_contracts
	$(PYTHON) tests/audit.py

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

.PHONY: bench-oracles
bench-oracles:
	$(PYTHON) tests/bench_oracles.py

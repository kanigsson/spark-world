include ../../tools/project.mk

GNATPROVE ?= $(SPARK_WORLD_PROVE)
PYTHON ?= python3
PROOF = $(GNATPROVE) -P slotrun.gpr -j$(JOBS) --checks-as-errors=on

.PHONY: build test prove flow
build:
	$(GPRBUILD) -p -P slotrun.gpr -j$(JOBS)
test: build
	$(PYTHON) tests/test_slotrun.py
flow:
	$(PROOF) --mode=flow
prove:
	$(PROOF) --level=2 --report=statistics

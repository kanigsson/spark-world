include ../project.mk

PROVERS ?= gnatprove
WORKERS ?= 3
REPS ?= 2
export GPRBUILD

.DEFAULT_GOAL := run
.PHONY: run check
check:
	python3 -m unittest -v test_history
	$(MAKE) -C ../../experiments/proof_frontiers check
	$(MAKE) -C ../../experiments/proof_patterns check

run: check
	python3 run.py --workers $(WORKERS) --reps $(REPS) $(OPTIONS) $(PROVERS)

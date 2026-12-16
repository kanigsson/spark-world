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

# A timing comparison needs fresh processes and no concurrent trials.
.PHONY: time
time: REPS = 3
time: check
	python3 run.py --workers 1 --reps $(REPS) --fresh $(OPTIONS) $(PROVERS)

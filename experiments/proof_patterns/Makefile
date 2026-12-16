include ../../tools/project.mk

GNATPROVE ?= $(SPARK_WORLD_PROVE)
FIELD_STEPS ?= 2500
PROOF = -P patterns.gpr -j$(JOBS) --checks-as-errors=on
.PHONY: build test test-contracts flow prove
build:
	$(GPRBUILD) -p -P patterns.gpr -j$(JOBS)
# The examples are small enough to execute their ghost models and invariants.
test test-contracts:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS)
	./obj/tests/check_patterns
flow:
	$(GNATPROVE) $(PROOF) --mode=flow
# Keep the guided proof separate from local flow and exploratory runs.
prove:
	$(GNATPROVE) $(PROOF) --subdirs=guided -XFIELD_STEPS=$(FIELD_STEPS) --timeout=10 --counterexamples=off --report=statistics

# Replay complete installations in parallel, each with four proof jobs.
PROVERS ?= gnatprove
REPS ?= 2
WORKERS ?= 2
export GPRBUILD
.PHONY: check replay
check:
	python3 -m unittest -v test_replay
replay: check
	python3 replay.py --reps $(REPS) --workers $(WORKERS) --field-steps $(FIELD_STEPS) $(PROVERS)

include ../../tools/project.mk

GNATPROVE ?= $(SPARK_WORLD_PROVE)
FIELD_STEPS ?= 2500
PROOF = -j$(JOBS) --checks-as-errors=on
GUIDED = $(PROOF) --subdirs=guided --timeout=10 --counterexamples=off --report=statistics
.PHONY: build test test-contracts flow prove
build:
	$(GPRBUILD) -p -P patterns.gpr -j$(JOBS)
	$(GPRBUILD) -p -P api.gpr -j$(JOBS)
# The examples are small enough to execute their ghost models and invariants.
test test-contracts:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS)
	./obj/tests/check_patterns
	./obj/tests/check_vectors
	./obj/tests/check_updates
	./obj/tests/check_copies
	./obj/tests/check_reversals
	./obj/tests/check_sorted
	./obj/tests/check_capacity
flow:
	$(GNATPROVE) -P patterns.gpr $(PROOF) --mode=flow
	$(GNATPROVE) -P api.gpr $(PROOF) --mode=flow
# Keep the guided proof separate from local flow and exploratory runs.
prove:
	$(GNATPROVE) -P patterns.gpr $(GUIDED) -XFIELD_STEPS=$(FIELD_STEPS)
	$(GNATPROVE) -P api.gpr $(GUIDED)

# Replay complete installations in parallel, each with four proof jobs.
PROVERS ?= gnatprove
REPS ?= 2
WORKERS ?= 2
export GPRBUILD
STUDIES = guidance api replace copy reverse sorted capacity prefix
REPLAYS = $(addprefix replay-,$(STUDIES))
.PHONY: check replay $(REPLAYS)
check:
	python3 -m unittest -v test_replay
replay-guidance: OPTIONS += --field-steps $(FIELD_STEPS)
$(REPLAYS): replay-%: check
	python3 replay.py --$*-only --reps $(REPS) --workers $(WORKERS) $(OPTIONS) $(PROVERS)
replay: check
	python3 replay.py --reps $(REPS) --workers $(WORKERS) --field-steps $(FIELD_STEPS) $(PROVERS)

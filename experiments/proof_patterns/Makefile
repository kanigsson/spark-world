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
.PHONY: check replay replay-api replay-replace replay-copy replay-reverse replay-sorted
check:
	python3 -m unittest -v test_replay
replay-api: check
	python3 replay.py --api-only --reps $(REPS) --workers $(WORKERS) $(OPTIONS) $(PROVERS)
replay-replace: check
	python3 replay.py --replace-only --reps $(REPS) --workers $(WORKERS) $(OPTIONS) $(PROVERS)
replay-copy: check
	python3 replay.py --copy-only --reps $(REPS) --workers $(WORKERS) $(OPTIONS) $(PROVERS)
replay-reverse: check
	python3 replay.py --reverse-only --reps $(REPS) --workers $(WORKERS) $(OPTIONS) $(PROVERS)
replay-sorted: check
	python3 replay.py --sorted-only --reps $(REPS) --workers $(WORKERS) $(OPTIONS) $(PROVERS)
replay: check
	python3 replay.py --reps $(REPS) --workers $(WORKERS) --field-steps $(FIELD_STEPS) $(PROVERS)

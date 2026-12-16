include ../../tools/project.mk

# Research uses a list of installations, independent of the library's normal pin.
PROVERS ?= gnatprove
REPS ?= 2
# Each proof uses two workers. Bound concurrent proofs to limit contention.
WORKERS ?= 3
export GPRBUILD

.PHONY: build test bench prove flow replay widths search cases check
test replay widths search cases: check
check:
	python3 -m unittest -v test_replay

build test bench:
	python3 replay.py $@
prove flow replay widths search cases:
	python3 replay.py $@ --reps $(REPS) --workers $(WORKERS) $(PROVERS)

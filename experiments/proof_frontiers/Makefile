include ../../tools/project.mk

# Research uses a list of installations, independent of the library's normal pin.
PROVERS ?= gnatprove
REPS ?= 2
# Each proof uses up to four jobs. Bound concurrent proofs to limit contention.
WORKERS ?= 3
export GPRBUILD

.PHONY: build test bench prove flow replay widths search cases arithmetic forms guidance scans check
test replay widths search cases arithmetic forms guidance scans: check
check:
	python3 -m unittest -v test_replay

build test bench:
	python3 replay.py $@
prove flow replay widths search cases arithmetic forms guidance scans:
	python3 replay.py $@ --reps $(REPS) --workers $(WORKERS) $(PROVERS)

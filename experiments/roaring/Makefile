include ../../tools/project.mk

# The complete library proof uses the repository's FSF prover pin.
GNATPROVE ?= $(SPARK_WORLD_PROVE)
FLAGS = -P roaring.gpr -j$(JOBS) --checks-as-errors=on

.PHONY: build test prove flow
build:
	$(GPRBUILD) -p -P roaring.gpr -j$(JOBS)
prove: build
	$(GNATPROVE) $(FLAGS) --level=2
	$(GNATPROVE) -P tests.gpr -u round_trip.adb --level=2 --checks-as-errors=on -j$(JOBS)
flow: build
	$(GNATPROVE) $(FLAGS) --mode=flow
test: build
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS)
	./bin/driver

.PHONY: bench
bench: test
	python3 tests/measure.py

.PHONY: differential
differential: test
	python3 tests/differential.py "$(CROARING)"

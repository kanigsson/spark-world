include ../../tools/project.mk

# The complete library proof uses the repository's FSF prover pin.
GNATPROVE ?= $(SPARK_WORLD_PROVE)
FLAGS = -P roaring.gpr -j$(JOBS) --checks-as-errors=on

.PHONY: build test prove flow
build:
	$(GPRBUILD) -p -P roaring.gpr -j$(JOBS)
prove:
	$(GNATPROVE) $(FLAGS) --level=2
flow:
	$(GNATPROVE) $(FLAGS) --mode=flow
test: build
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS)
	./bin/driver

.PHONY: bench
bench: test
	/usr/bin/time -f 'peak RSS %M KiB' ./bin/benchmark 200000 1
	/usr/bin/time -f 'peak RSS %M KiB' ./bin/benchmark 200000 997

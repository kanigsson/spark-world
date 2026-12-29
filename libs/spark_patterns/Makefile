include ../../tools/project.mk

# Use SPARKlib from the same distribution as the pinned prover.
GNATPROVE ?= $(SPARK_WORLD_PROVE)
PROOF_FLAGS = -XSPARKLIB_EXTERNALLY_BUILT=true --warnings=error --checks-as-errors=on -j$(JOBS)
# Start with Z3, which discharges most obligations on the pinned toolchain.
# Allow headroom for the quantified table and ordered search contracts on
# a cold run. Avoid counterexample generation on these large VCs.
PROVE = $(PROOF_FLAGS) --level=2 --prover=z3,cvc5,altergo --timeout=20 --counterexamples=off --report=fail

# Use the same driver for both libraries. The fast profile affects only
# spark_patterns and is opt-in outside the benchmarks.
BENCH_MODE ?= fast
BENCH_ARGS ?=
MEMORY_ARGS ?=

.PHONY: build test test-contracts test-fast test-compat differential flow prove \
        prove-client prove-lean test-export test-bridge bench memory patch-test
build:
	$(GPRBUILD) -p -P spark_patterns.gpr -j$(JOBS)
test:
	$(GPRBUILD) -p -P tests.gpr -XPATTERNS_BUILD=release -j$(JOBS)
	bin/release/test_patterns
test-contracts:
	$(GPRBUILD) -p -P tests.gpr -XPATTERNS_BUILD=checks -j$(JOBS)
	bin/checks/test_patterns
test-fast:
	$(GPRBUILD) -p -P tests.gpr -XPATTERNS_BUILD=fast -j$(JOBS)
	bin/fast/test_patterns
# Make the optional GNAT package renamings visible only to this client.
test-compat:
	$(GPRBUILD) -p -P clients.gpr -j$(JOBS)
	bin/clients/via_gnat
differential:
	$(GPRBUILD) -p -P tests.gpr -XPATTERNS_BUILD=release -j$(JOBS) check_patterns.adb
	python3 -B tests/differential.py
	python3 -B tests/characters.py
	python3 -B tests/windows.py
	python3 -B tests/nested.py
bench:
	$(GPRBUILD) -p -P tests.gpr -XPATTERNS_BUILD=$(BENCH_MODE) -j$(JOBS) bench_patterns.adb
	python3 -B tests/bench.py --binary bin/$(BENCH_MODE)/bench_patterns $(BENCH_ARGS)
# The stack probe switches to a painted stack on x86-64 Linux.
memory:
	PATTERNS_BUILD=$(BENCH_MODE) JOBS=$(JOBS) GPRBUILD=$(GPRBUILD) sh tests/measure/build.sh
	python3 -B tests/memory.py --binary bin/$(BENCH_MODE)/bench_storage $(MEMORY_ARGS)
patch-test:
	python3 -B patches/run.py --samples 0

flow:
	$(GNATPROVE) -P spark_patterns.gpr $(PROOF_FLAGS) --subdirs=flow --mode=flow --report=fail
prove:
	$(GNATPROVE) -P spark_patterns.gpr $(PROVE)
# Separate the clients from both the library and non-SPARK test harnesses.
prove-client:
	$(GNATPROVE) -P tests.gpr --subdirs=client -u verify_regexp.adb verify_regpat.adb verify_quote.adb $(PROVE)
# The total exporter uses the project's prover for SPARK legality.
export GNATPROVE
# Libadalang is needed to read the SPARK equations.
LEAN_PYTHON ?= python3
prove-lean:
	$(LEAN_PYTHON) -B lean/check.py
test-export:
	$(LEAN_PYTHON) -B lean/test_export.py
# Run the theorem audit and compare both Lean computations with Ada.
test-bridge:
	$(GPRBUILD) -p -P tests.gpr -XPATTERNS_BUILD=release -j$(JOBS) spark_regpat-model_traces.adb
	$(LEAN_PYTHON) -B lean/check.py --replay bin/release/spark_regpat-model_traces

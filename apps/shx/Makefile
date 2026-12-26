include ../../tools/project.mk

GNATPROVE ?= $(SPARK_WORLD_PROVE)

.PHONY: build test test-contracts flow prove
build:
	$(GPRBUILD) -p -P shx.gpr -j$(JOBS)

test: build
	$(GPRBUILD) -p -P tests/tests.gpr -j$(JOBS)
	obj/tests/test_batches
	python3 tests/test_shx.py

test-contracts:
	$(GPRBUILD) -p -P shx.gpr -j$(JOBS) -XSHX_CONTRACTS=on --subdirs=contracts
	$(GPRBUILD) -p -P tests/tests.gpr -j$(JOBS) -XSHX_CONTRACTS=on --subdirs=contracts
	obj/tests/contracts/test_batches
	python3 tests/test_shx.py bin/contracts/shx

# Isolate proof summaries from prior runs of the shared libraries.
# Reject implicit assumptions about calls across that boundary.
flow prove:
	$(GNATPROVE) -P shx.gpr --no-subprojects --subdirs=shx-proof \
		--warnings=error --checks-as-errors=on --mode=$@ -j$(JOBS)

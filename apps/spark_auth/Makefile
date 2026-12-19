include ../../tools/project.mk

# All policy and state units must pass on the repository's pinned prover.
GNATPROVE ?= $(SPARK_WORLD_PROVE)
PROOF = $(GNATPROVE) -P spark_auth_core.gpr -U -j$(JOBS) --checks-as-errors=on
.PHONY: build test proxy-test prove flow
build:
	$(GPRBUILD) -p -P spark_auth.gpr -j$(JOBS)
proxy-test:
	python3 tests/proxy.py
test: build proxy-test
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS)
	bin/core_tests
prove:
	$(PROOF) --level=2
flow:
	$(PROOF) --mode=flow

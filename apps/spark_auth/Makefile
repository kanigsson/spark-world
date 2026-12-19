include ../../tools/project.mk

# All policy and state units must pass on the repository's pinned prover.
GNATPROVE ?= $(SPARK_WORLD_PROVE)
PROOF = $(GNATPROVE) -P spark_auth_core.gpr -U -j$(JOBS) --checks-as-errors=on
.PHONY: build test proxy-test prove flow
build:
	$(GPRBUILD) -p -P spark_auth.gpr -j$(JOBS)
	cp spark-authctl bin/
proxy-test:
	python3 tests/proxy.py
test: build proxy-test
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS)
	bin/core_tests
	python3 tests/service.py
prove:
	$(PROOF) --level=2
flow:
	$(PROOF) --mode=flow
.PHONY: browser-test bench
browser-test: test-clock
	python3 tests/browser.py
bench: build
	python3 tests/load.py

# A separate binary lets the browser test move past deadlines in seconds.
.PHONY: test-clock
# Use the same compiler as GPRbuild even if there is no system cc.
CC = gcc
test-clock: build
	$(CC) -c tests/test_clock.c -o obj/test_clock.o
	$(GPRBUILD) -p -P spark_auth.gpr -o clock_test -largs $(CURDIR)/obj/test_clock.o -Wl,--wrap=auth_now

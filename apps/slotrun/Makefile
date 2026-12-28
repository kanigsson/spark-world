include ../../tools/project.mk

GNATPROVE ?= $(SPARK_WORLD_PROVE)
PYTHON ?= python3
PROOF = $(GNATPROVE) -P slotrun.gpr -j$(JOBS) --checks-as-errors=on

.PHONY: build test prove flow
build:
	$(GPRBUILD) -p -P slotrun.gpr -j$(JOBS)
test: build
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS)
	./bin/test_policy
	$(PYTHON) tests/test_slotrun.py

ifeq ($(shell uname -s),Linux)
# Exercise the same native objects as the CLI, with failures injected
# after creating the launch pipe and after waiting for the child.
CC = gcc
.PHONY: test-linux
test: test-linux
test-linux: build
	$(CC) -Isrc -Wall -Wextra tests/test_linux.c obj/run.o obj/run-unix.o \
	  -Wl,--wrap=clock_gettime,--wrap=wait4 -o obj/test_linux
	./obj/test_linux 2>obj/test_linux.err || { cat obj/test_linux.err >&2; exit 1; }
endif

flow:
	$(PROOF) --mode=flow
prove:
	$(PROOF) --level=2 --report=statistics

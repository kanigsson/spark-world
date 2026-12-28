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
# Test descriptor ownership across repeated calls, then relink the CLI
# with failing syscalls to check the SPARK driver and its status log.
CC = gcc
.PHONY: test-linux
test: test-linux
test-linux: build
	$(CC) -Isrc -Wall -Wextra tests/test_linux.c obj/run.o obj/run-unix.o \
	  -Wl,--wrap=clock_gettime,--wrap=wait4 -o obj/test_linux
	./obj/test_linux 2>obj/test_linux.err || { cat obj/test_linux.err >&2; exit 1; }
	$(CC) -Wall -Wextra -c tests/cleanup_faults.c -o obj/cleanup_faults.o
	$(GPRBUILD) -P slotrun.gpr -o slotrun_faults -largs \
	  "$(CURDIR)/obj/cleanup_faults.o" -Wl,--wrap=setpgid,--wrap=kill,--wrap=waitpid
	$(PYTHON) tests/test_cleanup.py bin/slotrun_faults
endif

flow:
	$(PROOF) --mode=flow
prove:
	$(PROOF) --level=2 --report=statistics

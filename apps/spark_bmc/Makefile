include ../../tools/project.mk
GNATPROVE ?= $(SPARK_WORLD_PROVE)
BMC_PYTHON ?= python3
# The AIGER reader and trace printer are I/O adapters. SAT proves separately.
PROOF_FLAGS = -P spark_bmc.gpr -u bmc.adb --subdirs=bmc-proof -j$(JOBS) --checks-as-errors=on

.PHONY: build test test-contracts prove flow
build:
	$(GPRBUILD) -p -P spark_bmc.gpr -j$(JOBS)
test: build test-crash
	python3 tests/test_bmc.py
.PHONY: test-crash crash
crash: build
	$(BMC_PYTHON) examples/crash.py $(ARGS)

test-crash: build
	python3 ../../experiments/crash_kv/scripts/expand.py --check
	$(BMC_PYTHON) tests/test_crash.py
	$(BMC_PYTHON) examples/journal.py --replay
test-contracts:
	$(GPRBUILD) -p -P spark_bmc.gpr -XMODE=contracts -j$(JOBS)
	BMC_BIN=bin/contracts/spark-bmc python3 tests/test_bmc.py --small
prove:
	$(GNATPROVE) $(PROOF_FLAGS) --level=2 --prover=z3,cvc5 --timeout=5 --report=statistics
flow:
	$(GNATPROVE) $(PROOF_FLAGS) --mode=flow

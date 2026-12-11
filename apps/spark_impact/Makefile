include ../../tools/project.mk

GNATPROVE ?= $(SPARK_WORLD_PROVE)
# The worker handles text I/O. Directed_Graphs has its own proof target.
PROOF_FLAGS = -P spark_impact.gpr -u impact_plans.adb --subdirs=impact-proof -j$(JOBS) --checks-as-errors=on
.PHONY: build test test-contracts prove flow
build:
	$(GPRBUILD) -p -P spark_impact.gpr -j$(JOBS)
	cp spark-impact bin/spark-impact
test: build
	python3 tests/test_impact.py
test-contracts:
	$(GPRBUILD) -p -P spark_impact.gpr -XMODE=contracts -j$(JOBS)
	cp spark-impact bin/contracts/spark-impact
	IMPACT_BIN=bin/contracts/spark-impact python3 tests/test_impact.py
prove:
	$(GNATPROVE) $(PROOF_FLAGS) --level=2 --prover=z3,cvc5 --timeout=10 --report=statistics
flow:
	$(GNATPROVE) $(PROOF_FLAGS) --mode=flow

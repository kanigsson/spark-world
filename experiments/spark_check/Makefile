include ../../tools/project.mk
GNATPROVE ?= $(SPARK_WORLD_PROVE)
CHECK_PYTHON ?= python3
# Text and project I/O are trusted. The solver proves separately.
PROOF_FLAGS = -P spark_check.gpr -u transitions.adb scalars.adb --checks-as-errors=on -j$(JOBS)

.PHONY: build test check bench prove flow
build:
	$(GPRBUILD) -p -P spark_check.gpr -j$(JOBS)
	$(MAKE) -C ../../apps/spark_bmc build
check: build
	$(CHECK_PYTHON) check.py $(ARGS)
test: build
	$(GPRBUILD) -p -P examples/examples.gpr enumerate.adb
	$(CHECK_PYTHON) -u tests/test_check.py
bench: build
	$(CHECK_PYTHON) tests/bench.py
prove:
	$(GNATPROVE) $(PROOF_FLAGS) --level=2 --prover=z3,cvc5 --timeout=5
flow:
	$(GNATPROVE) $(PROOF_FLAGS) --mode=flow

# Compare the default examples' contracts with deductive proof. Finite
# contains deliberate failures and belongs only to the differential tests.
.PHONY: prove-examples
prove: prove-examples
prove-examples:
	$(GNATPROVE) -P examples/examples.gpr -u rings.adb arena.adb --level=2 -j$(JOBS) --timeout=8 --prover=z3,cvc5 --subdirs=deductive --checks-as-errors=on

include ../../tools/project.mk

GNATPROVE ?= $(SPARK_WORLD_PROVE)
PROOF_FLAGS = -P spark_rewrite_data.gpr --warnings=error --checks-as-errors=on --report=fail -j$(JOBS)
PROVERS = --level=2 --prover=z3,cvc5,altergo --timeout=8 --counterexamples=off

.PHONY: build flow prove
build:
	$(GPRBUILD) -p -P spark_rewrite_data.gpr -j$(JOBS)
flow:
	$(GNATPROVE) $(PROOF_FLAGS) --subdirs=flow --mode=flow
prove:
	$(GNATPROVE) $(PROOF_FLAGS) $(PROVERS)

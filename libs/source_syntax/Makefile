include ../../tools/project.mk

# Lexical classification deliberately has a Silver verification target.
GNATPROVE ?= $(SPARK_WORLD_PROVE)
.PHONY: build test prove flow
build:
	$(GPRBUILD) -p -P source_syntax.gpr -j$(JOBS)
test:
	$(GPRBUILD) -p -P tests/tests.gpr -j$(JOBS)
	tests/test_syntax
prove:
	$(GNATPROVE) -P source_syntax.gpr --subdirs=syntax-proof -u source_syntax.adb source_syntax-lexing.adb --level=2 --timeout=20 --prover=cvc5,z3 --warnings=error --checks-as-errors=on -j$(JOBS)
flow:
	$(GNATPROVE) -P source_syntax.gpr --subdirs=syntax-proof --mode=flow --warnings=error -j$(JOBS)

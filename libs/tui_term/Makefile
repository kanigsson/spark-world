include ../../tools/project.mk

# OS/session adapters are deliberately outside SPARK; the output core opts in.
GNATPROVE ?= $(SPARK_WORLD_PROVE)
.PHONY: build test prove flow
build:
	$(GPRBUILD) -p -P tui_term.gpr -j$(JOBS)
test:
	$(GPRBUILD) -p -P tests/tests.gpr -XMODE=debug -j$(JOBS)
	tests/test_output
prove:
	$(GNATPROVE) -P tui_term.gpr --subdirs=terminal-proof -u tui-term-output.adb --level=2 --timeout=20 --prover=cvc5,z3 --warnings=error --checks-as-errors=on -j$(JOBS)
flow:
	$(GNATPROVE) -P tui_term.gpr --subdirs=terminal-proof -u tui-term-output.adb --mode=flow --warnings=error -j$(JOBS)

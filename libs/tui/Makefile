include ../../tools/project.mk

# The library's pure units prove with the pinned FSF prover.
GNATPROVE ?= $(SPARK_WORLD_PROVE)
.PHONY: build test prove flow
build:
	$(GPRBUILD) -p -P tui.gpr -j$(JOBS)
test:
	$(GPRBUILD) -p -P tests/tests.gpr -XMODE=debug -j$(JOBS)
	@for suite in width text surface input engine pager app_kit panes; do tests/test_$$suite || exit $$?; done
prove:
	$(GNATPROVE) -P tui.gpr --subdirs=tui-proof --level=2 --timeout=20 --prover=cvc5,z3 --warnings=error --checks-as-errors=on -j$(JOBS)
flow:
	$(GNATPROVE) -P tui.gpr --subdirs=tui-proof --mode=flow --warnings=error -j$(JOBS)

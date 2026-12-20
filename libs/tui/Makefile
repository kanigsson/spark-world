include ../../tools/project.mk

# The library's pure units prove with the pinned FSF prover.
GNATPROVE ?= $(FSF_PROVE)
.PHONY: build test test-contracts prove flow
build:
	$(GPRBUILD) -p -P tui.gpr -j$(JOBS)
# The exhaustive layout oracle uses the release library: executing recursive
# ghost pixel models for every case is deliberately reserved for focused tests.
test:
	$(GPRBUILD) -p -P tests/tests.gpr -XMODE=release -j$(JOBS)
	@for suite in width text surface input engine pager app_kit panes pager_layout utf8; do tests/test_$$suite || exit $$?; done
test-contracts:
	$(GPRBUILD) -p -P tests/tests.gpr -XMODE=debug -j$(JOBS)
	@for suite in width text surface input engine pager app_kit panes; do tests/test_$$suite || exit $$?; done
# Alt-Ergo instantiates the column-wise Pixel equality at Advance_Cell
# in tui-pager-render.adb. The other two provers can time out there.
prove:
	$(GNATPROVE) -P tui.gpr --no-subprojects --subdirs=tui-proof --level=2 --timeout=20 --prover=cvc5,z3,altergo --warnings=error --checks-as-errors=on -j$(JOBS)
flow:
	$(GNATPROVE) -P tui.gpr --no-subprojects --subdirs=tui-proof --mode=flow --warnings=error -j$(JOBS)

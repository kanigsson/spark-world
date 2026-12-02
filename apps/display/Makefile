include ../../tools/project.mk

# unicode_text uses the SPARKlib Unicode units shipped with SPARK Pro.
GNATPROVE ?= gnatprove
PROVE_JOBS ?= 4
PYTHON ?= python3

.PHONY: build test test-reference prove flow
build:
	$(GPRBUILD) -P display.gpr -j$(JOBS)
test: build
	$(PYTHON) tests/test_display.py
test-reference: build
	$(PYTHON) tests/test_display.py --reference $(if $(ION_TEST_CORPUS),--corpus "$(ION_TEST_CORPUS)")
prove:
	# Keep the OS adapter outside proof; dependencies have separate targets.
	# Use installed SPARKlib contracts, consistently with libs/ion.
	$(GNATPROVE) -P display_core.gpr --no-subprojects -XSPARKLIB_EXTERNALLY_BUILT=true -j$(PROVE_JOBS)
	$(MAKE) -C ../../libs/ion prove
	$(MAKE) -C ../../libs/command_protocol prove
flow:
	$(GNATPROVE) -P display_core.gpr --no-subprojects -XSPARKLIB_EXTERNALLY_BUILT=true --mode=flow -j$(PROVE_JOBS)
	$(MAKE) -C ../../libs/ion flow
	$(MAKE) -C ../../libs/command_protocol flow

include ../../tools/project.mk
# unicode_text uses the SPARKlib Unicode units shipped with SPARK Pro.
GNATPROVE ?= gnatprove
PROVE_JOBS ?= 4
PYTHON ?= python3
.PHONY: build test test-reference prove flow
build:
	$(GPRBUILD) -P ion_tools.gpr -j$(JOBS)
test: build
	$(MAKE) -C ../../apps/files build
	$(MAKE) -C ../../apps/display build
	$(PYTHON) tests/test_tools.py
test-reference: build
	$(MAKE) -C ../../apps/files build
	$(MAKE) -C ../../apps/display build
	$(PYTHON) tests/test_tools.py --reference
prove:
	# Keep OS/process adapters outside the proof; dependencies prove separately.
	$(GNATPROVE) -P ion_tools_core.gpr --no-subprojects -XSPARKLIB_EXTERNALLY_BUILT=true -j$(PROVE_JOBS)
flow:
	$(GNATPROVE) -P ion_tools_core.gpr --no-subprojects -XSPARKLIB_EXTERNALLY_BUILT=true --mode=flow -j$(PROVE_JOBS)

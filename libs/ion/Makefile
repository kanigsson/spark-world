include ../../tools/project.mk

# unicode_text uses the SPARKlib Unicode units shipped with SPARK Pro.
GNATPROVE ?= gnatprove
PROVE_JOBS ?= 4
PYTHON ?= python3

.PHONY: build test test-reference prove flow
build:
	$(GPRBUILD) -P ion.gpr -j$(JOBS)
test:
	$(GPRBUILD) -P tests/tests.gpr -j$(JOBS)
	$(PYTHON) tests/test_codec.py
test-reference:
	$(GPRBUILD) -P tests/tests.gpr -j$(JOBS)
	$(PYTHON) tests/test_codec.py --reference
prove:
	# SPARKlib ships with SPARK Pro; use its installed contracts, as
	# unicode_text does. Dependency proofs have their own project targets.
	$(GNATPROVE) -P ion.gpr --no-subprojects -XSPARKLIB_EXTERNALLY_BUILT=true -j$(PROVE_JOBS)
flow:
	$(GNATPROVE) -P ion.gpr --no-subprojects -XSPARKLIB_EXTERNALLY_BUILT=true --mode=flow -j$(PROVE_JOBS)

include ../../tools/project.mk

# unicode_text uses the SPARKlib Unicode units shipped with SPARK Pro.
GNATPROVE ?= gnatprove
PYTHON ?= python3
PROOF_FLAGS = -XSPARKLIB_EXTERNALLY_BUILT=true --checks-as-errors=on -j$(JOBS)

.PHONY: build test prove flow
build:
	$(GPRBUILD) -P json.gpr -j$(JOBS)

test:
	# The differential driver builds all three test mains with -XMODE=debug.
	$(PYTHON) tests/run_tests.py
	./tests/test_walk
	./tests/test_unicode

# Check the JSON library and its Unicode proof client in dependency order.
flow: PROOF_FLAGS += --mode=flow
prove flow: build
	$(GNATPROVE) -P json.gpr --no-subprojects $(PROOF_FLAGS)
	$(GNATPROVE) -P tests/proof/proof_clients.gpr --no-subprojects $(PROOF_FLAGS)

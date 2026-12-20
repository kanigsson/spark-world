include ../../tools/project.mk

.PHONY: build test prove flow
build: check-fsf-compiler
	$(GPRBUILD) -P array_search.gpr --subdirs=fsf -j$(JOBS)
test: check-fsf-compiler
	$(GPRBUILD) -P tests/tests.gpr --subdirs=fsf -j$(JOBS)
	obj/tests/fsf/bound_tests

# GNATprove analyzes the generic bodies through their instances.
PROOF_FLAGS = -P tests/tests.gpr --subdirs=fsf -u search_examples.adb --checks-as-errors=on -j$(JOBS)
prove:
	$(FSF_PROVE) $(PROOF_FLAGS) --level=2
flow:
	$(FSF_PROVE) $(PROOF_FLAGS) --mode=flow

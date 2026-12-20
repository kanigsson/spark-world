include ../../tools/project.mk

.PHONY: build test prove flow
build: check-fsf-compiler
	$(GPRBUILD) -P seeded_random.gpr --subdirs=fsf -j$(JOBS)
test: check-fsf-compiler
	$(GPRBUILD) -P tests/tests.gpr --subdirs=fsf -j$(JOBS)
	obj/tests/fsf/random_tests

PROOF_FLAGS = -P seeded_random.gpr --subdirs=fsf --checks-as-errors=on -j$(JOBS)
prove:
	$(FSF_PROVE) $(PROOF_FLAGS) --level=2
flow:
	$(FSF_PROVE) $(PROOF_FLAGS) --mode=flow

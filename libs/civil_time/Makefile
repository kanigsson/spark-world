include ../../tools/project.mk

.PHONY: build test prove flow
build: check-fsf-compiler
	$(GPRBUILD) -P civil_time.gpr --subdirs=fsf -j$(JOBS)
test: check-fsf-compiler
	$(GPRBUILD) -P tests/tests.gpr --subdirs=fsf -j$(JOBS)
	obj/tests/fsf/calendar_tests

# Keep the proof summary separate from other clients of Ore.
PROOF_FLAGS = -P civil_time.gpr --no-subprojects --subdirs=civil-time --checks-as-errors=on -j$(JOBS)
prove:
	$(FSF_PROVE) $(PROOF_FLAGS) --level=2
flow:
	$(FSF_PROVE) $(PROOF_FLAGS) --mode=flow

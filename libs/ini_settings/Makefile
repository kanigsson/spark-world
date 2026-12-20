include ../../tools/project.mk

.PHONY: build test prove flow
build: check-fsf-compiler
	$(GPRBUILD) -P ini_settings.gpr --subdirs=fsf -j$(JOBS)
test: check-fsf-compiler
	$(GPRBUILD) -P tests/tests.gpr --subdirs=fsf -j$(JOBS)
	obj/tests/fsf/settings_tests

# Keep the proof summary separate from other clients of Ore.
PROOF_FLAGS = -P ini_settings.gpr --no-subprojects --subdirs=ini_settings --checks-as-errors=on -j$(JOBS)
prove:
	$(FSF_PROVE) $(PROOF_FLAGS) --level=2
flow:
	$(FSF_PROVE) $(PROOF_FLAGS) --mode=flow

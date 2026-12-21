include ../../tools/project.mk

.PHONY: build test prove flow
build: check-fsf-compiler
	$(GPRBUILD) -P host_io.gpr --subdirs=fsf -j$(JOBS)
test: check-fsf-compiler
	$(GPRBUILD) -P tests/tests.gpr --subdirs=fsf -j$(JOBS)
	python3 tests/test_host.py
	python3 tests/test_addresses.py

# Keep the proof summary separate from other clients of Fast_Strings.
PROOF_FLAGS = -P host_io.gpr --no-subprojects --subdirs=host-io --checks-as-errors=on -j$(JOBS)
prove:
	$(FSF_PROVE) $(PROOF_FLAGS) --level=2 --timeout=10
	$(FSF_PROVE) -P tests/ownership.gpr --subdirs=host-good -u proper_use.adb --level=2 --checks-as-errors=on -j$(JOBS)
flow:
	$(FSF_PROVE) $(PROOF_FLAGS) --mode=flow
.PHONY: test-ownership
test-ownership:
	python3 tests/check_ownership.py $(FSF_PROVE)

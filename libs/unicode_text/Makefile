include ../../tools/project.mk

# Use SPARK Pro and its SPARK.Strings.Unicode units from the environment.
GNATPROVE ?= gnatprove
PROOF_FLAGS = -P unicode_text.gpr -XSPARKLIB_EXTERNALLY_BUILT=true --checks-as-errors=on -j$(JOBS)

.PHONY: build test prove flow
build:
	$(GPRBUILD) -P unicode_text_lib.gpr -j$(JOBS)

test:
	$(GPRBUILD) -P tests/runtime/runtime_tests.gpr -j$(JOBS)
	./obj/runtime_tests/utf_8_tests
	./obj/runtime_tests/plain_string_tests
	./obj/runtime_tests/bounded_string_tests
	./obj/runtime_tests/owned_string_tests

# Analyze the library and proof clients against SPARKlib's public contracts.
prove: build
	$(GNATPROVE) $(PROOF_FLAGS)

flow: build
	$(GNATPROVE) $(PROOF_FLAGS) --mode=flow

# Deliberately faulty clients are checked separately from the positive proof.
.PHONY: test-reclamation
test-reclamation: build
	python3 tests/reclamation/check.py $(GNATPROVE)

include ../../tools/project.mk

# unicode_text uses the SPARKlib Unicode units shipped with SPARK Pro.
GNATPROVE ?= gnatprove
PROVE_JOBS ?= 4

.PHONY: build test test-reference prove flow
build:
	$(GPRBUILD) -P command_protocol.gpr -j$(JOBS)
# Both clients test the shared descriptors and emitted ISL contracts end to end.
test:
	$(MAKE) -C ../../apps/files test
	$(MAKE) -C ../../apps/display test
test-reference:
	$(MAKE) -C ../../apps/files test-reference
prove:
	$(GNATPROVE) -P command_protocol.gpr --no-subprojects -XSPARKLIB_EXTERNALLY_BUILT=true -j$(PROVE_JOBS)
flow:
	$(GNATPROVE) -P command_protocol.gpr --no-subprojects -XSPARKLIB_EXTERNALLY_BUILT=true --mode=flow -j$(PROVE_JOBS)

# Give the argument proof its own directory. The previous standalone
# option project stored Command_Options in the test object directory.
# Reusing that directory counts both copies after the project split.
.PHONY: prove-options test-options
prove-options:
	$(FSF_PROVE) -P tests/options.gpr --subdirs=command-args -u command_choices.ads command_options.adb option_order.adb --level=2 --checks-as-errors=on -j$(JOBS)
test-options: check-fsf-compiler
	$(GPRBUILD) -P tests/options.gpr --subdirs=fsf -j$(JOBS)
	obj/options/fsf/option_tests

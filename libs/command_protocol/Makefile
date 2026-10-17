include ../../tools/project.mk

GNATPROVE ?= $(SPARK_WORLD_PROVE)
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

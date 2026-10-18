include ../../tools/project.mk
GNATPROVE ?= $(SPARK_WORLD_PROVE)
PROVE_JOBS ?= 4
.PHONY: build test prove flow
build:
	$(GPRBUILD) -P stream_types.gpr -j$(JOBS)
test:
	$(GPRBUILD) -P tests/tests.gpr -j$(JOBS)
	./obj/tests/unit_tests
prove:
	# Dependencies use separate proof targets and installed SPARKlib contracts.
	$(GNATPROVE) -P stream_types.gpr --no-subprojects -XSPARKLIB_EXTERNALLY_BUILT=true -j$(PROVE_JOBS)
flow:
	$(GNATPROVE) -P stream_types.gpr --no-subprojects -XSPARKLIB_EXTERNALLY_BUILT=true --mode=flow -j$(PROVE_JOBS)

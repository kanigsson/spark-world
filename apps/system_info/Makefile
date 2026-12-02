include ../../tools/project.mk
# unicode_text uses the SPARKlib Unicode units shipped with SPARK Pro.
GNATPROVE ?= gnatprove
PROVE_JOBS ?= 4
PYTHON ?= python3
.PHONY: build test test-reference test-build prove flow
build:
	$(GPRBUILD) -P system_info.gpr -j$(JOBS)
test-build: build
	$(GPRBUILD) -P tests/tests.gpr -j$(JOBS)
	$(MAKE) -C ../../apps/display build
	$(MAKE) -C ../../apps/ion_tools build
test: test-build
	./obj/tests/unit_tests
	$(PYTHON) tests/test_system_info.py
test-reference: test-build
	./obj/tests/unit_tests
	$(PYTHON) tests/test_system_info.py --reference $(if $(ION_SCHEMA_ORACLE),--schema-oracle "$(ION_SCHEMA_ORACLE)")
prove:
	# OS access is outside the proof; dependencies have separate proof targets.
	$(GNATPROVE) -P system_info_core.gpr --no-subprojects -XSPARKLIB_EXTERNALLY_BUILT=true -j$(PROVE_JOBS)
flow:
	$(GNATPROVE) -P system_info_core.gpr --no-subprojects -XSPARKLIB_EXTERNALLY_BUILT=true --mode=flow -j$(PROVE_JOBS)

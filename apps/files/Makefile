include ../../tools/project.mk

GNATPROVE ?= $(SPARK_WORLD_PROVE)
PROVE_JOBS ?= 4
PYTHON ?= python3

.PHONY: build test test-reference prove flow
build:
	$(GPRBUILD) -P files.gpr -j$(JOBS)
test: build
	$(MAKE) -C ../../apps/display build
	$(PYTHON) tests/test_files.py
test-reference: build
	$(MAKE) -C ../../apps/display build
	$(PYTHON) tests/test_files.py --reference $(if $(ION_SCHEMA_ORACLE),--schema-oracle "$(ION_SCHEMA_ORACLE)")
prove:
	$(GNATPROVE) -P files_core.gpr --no-subprojects -XSPARKLIB_EXTERNALLY_BUILT=true -j$(PROVE_JOBS)
flow:
	$(GNATPROVE) -P files_core.gpr --no-subprojects -XSPARKLIB_EXTERNALLY_BUILT=true --mode=flow -j$(PROVE_JOBS)

include ../../tools/project.mk

PYTHON ?= python3

.PHONY: build test test-reference prove flow
build:
	$(GPRBUILD) -P display.gpr -j$(JOBS)
test: build
	$(PYTHON) tests/test_display.py
test-reference: build
	$(PYTHON) tests/test_display.py --reference $(if $(ION_TEST_CORPUS),--corpus "$(ION_TEST_CORPUS)")
prove:
	$(MAKE) -C ../../libs/ion prove
	$(MAKE) -C ../../libs/command_protocol prove
flow:
	$(MAKE) -C ../../libs/ion flow
	$(MAKE) -C ../../libs/command_protocol flow

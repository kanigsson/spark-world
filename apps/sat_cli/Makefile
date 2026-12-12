include ../../tools/project.mk

.PHONY: build test test-contracts prove flow
build:
	$(GPRBUILD) -p -P sat_cli.gpr -j$(JOBS)
test: build
	python3 tests/test_cli.py
test-contracts:
	$(GPRBUILD) -p -P sat_cli.gpr -XMODE=contracts -j$(JOBS)
	SAT_BIN=bin/contracts/spark-sat python3 tests/test_cli.py
# The executable is an I/O adapter. Parsing and solving live in spark_sat.
prove flow:
	$(MAKE) -C ../../libs/spark_sat $@

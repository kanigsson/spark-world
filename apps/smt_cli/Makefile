include ../../tools/project.mk

.PHONY: build test test-contracts prove flow differential bench
build:
	$(GPRBUILD) -p -P smt_cli.gpr -j$(JOBS)
test: build
	python3 tests/test_cli.py
test-contracts:
	$(GPRBUILD) -p -P smt_cli.gpr -j$(JOBS) -XMODE=contracts
	SMT_BIN=bin/contracts/spark-smt python3 tests/test_cli.py
# Command parsing, type checking and lowering live outside the library proof.
prove flow:
	$(MAKE) -C ../../libs/spark_smt $@
differential: build
	python3 tests/differential.py
bench: build
	python3 bench/schedule.py

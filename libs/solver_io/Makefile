include ../../tools/project.mk

export SPARK_PROVER := $(abspath spark-prover)
.PHONY: build test test-contracts bench flow prove
build:
	$(MAKE) -C ../../apps/sat_cli build
	$(MAKE) -C ../../apps/smt_cli build
	$(MAKE) -C ../../apps/spark_bmc build
test: build
	python3 tests/failures.py
	cd ../../apps/sat_cli && python3 tests/test_cli.py --external
	cd ../../apps/smt_cli && python3 tests/differential.py --external
	cd ../../apps/spark_bmc && python3 tests/test_bmc.py --small --external
# Only small inputs here. Ghost contracts can enumerate all assignments.
test-contracts:
	$(MAKE) -C ../../apps/sat_cli test-contracts
	$(MAKE) -C ../../apps/smt_cli test-contracts
	$(MAKE) -C ../../apps/spark_bmc test-contracts
	python3 tests/failures.py --contracts
bench: build
	python3 bench.py $(ARGS)
# All executable proof obligations are in the validators. This project is I/O.
flow prove:
	$(MAKE) -C ../../libs/spark_sat $@
	$(MAKE) -C ../../libs/spark_smt $@
	$(MAKE) -C ../../apps/spark_bmc $@

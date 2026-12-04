include ../../tools/project.mk

.PHONY: build test test-contracts prove flow
build:
	alr build

test:
	JOBS=$(JOBS) alr test

# Execute the ghost contracts on the small inputs selected by each test main.
test-contracts:
	JOBS=$(JOBS) alr exec -- sh scripts/test.sh --contracts

# The verification manifest selects the FSF release used for the whole-library proof.
prove:
	JOBS=$(JOBS) ./scripts/prove.sh

flow:
	alr -C verification exec -- gnatprove -P "$(CURDIR)/spark_sais.gpr" -U --mode=flow -j$(JOBS)

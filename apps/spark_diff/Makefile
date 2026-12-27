#  The repository-wide preamble: the developer's own overrides, the tool pins,
#  the shared defaults and the format targets. Must come first.
include ../../tools/project.mk

#  Pinned: this project proves clean under the pinned prover, so it states
#  which prover that is rather than trusting PATH. See tools/toolchain.mk.
GNATPROVE ?= $(SPARK_WORLD_PROVE)

# GNATprove analyzes generic bodies through the concrete instances in src.
# Include the sequence engine's two standalone helpers and the actual Ore
# text implementations in the same receipt. Ore's bit and buffer proofs
# live in ore.gpr. Its object files are shared by clients on other toolchains.
DIFF_UNITS := $(notdir $(wildcard src/*.ad[bs]))
PROOF_SCOPE := --subdirs=spark-diff -u $(DIFF_UNITS) diff_bit_blocks.adb diff_increasing.adb ore.ads ore-images.adb ore-decimals.adb ore-records.adb

.PHONY: build test test-contracts prove flow
build:
	$(GPRBUILD) -P tools.gpr -j$(JOBS)

test: build
	bin/test_diff
	bin/test_interning
	bin/test_hunks
	python3 tests/test_cli.py
	python3 tests/test_trace.py
	python3 tests/test_merge.py
	python3 tests/test_patch.py

test-contracts:
	$(GPRBUILD) -P tools.gpr -XDIFF_BUILD=checks -j$(JOBS)
	bin/checks/test_diff
	bin/checks/test_interning
	bin/checks/test_hunks
	DIFF_BIN=bin/checks/spark-diff python3 tests/test_cli.py
	DIFF_BIN=bin/checks/spark-diff python3 tests/test_trace.py
	MERGE_BIN=bin/checks/spark-merge python3 tests/test_merge.py
	PATCH_BIN=bin/checks/spark-patch python3 tests/test_patch.py

flow:
	$(GNATPROVE) -P spark_diff.gpr $(PROOF_SCOPE) --mode=flow -j$(JOBS)

prove:
	$(GNATPROVE) -P spark_diff.gpr $(PROOF_SCOPE) --level=2 --timeout=20 --prover=cvc5,z3 --counterexamples=off -j$(JOBS)

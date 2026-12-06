include ../../tools/project.mk

# The three computational units prove their functional contracts with the pinned prover.
GNATPROVE ?= $(SPARK_WORLD_PROVE)
# Isolate the receipt from the separate proof of spark_diff and its dependencies.
PROOF_SCOPE := --subdirs=repo-proof -u repo_text.adb repo_edits.adb repo_search.adb
.PHONY: build test prove flow
build:
	$(GPRBUILD) -p -P repo.gpr -j$(JOBS)
	cp repo bin/repo
test: build
	python3 tests/test_repo.py
prove:
	$(GNATPROVE) -P repo_core.gpr $(PROOF_SCOPE) --level=2 -j$(JOBS)
flow:
	$(GNATPROVE) -P repo_core.gpr $(PROOF_SCOPE) --mode=flow -j$(JOBS)

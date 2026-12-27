include ../../tools/project.mk

GNATPROVE ?= $(SPARK_WORLD_PROVE)
PROOF = -P instances.gpr -j$(JOBS)

.PHONY: build test test-contracts prove flow
build:
	$(GPRBUILD) -p -P instances.gpr -j$(JOBS)
test: build
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS)
	bin/test_comparisons
	bin/test_correspondence
	$(MAKE) -C ../../apps/spark_diff test
test-contracts:
	$(GPRBUILD) -p -P tests.gpr -XDIFF_BUILD=checks --subdirs=checks -j$(JOBS) test_comparisons.adb test_correspondence.adb
	bin/checks/test_comparisons
	bin/checks/test_correspondence
prove:
	$(GNATPROVE) $(PROOF) --level=2 --timeout=20 --prover=cvc5,z3 --counterexamples=off
flow:
	$(GNATPROVE) $(PROOF) --mode=flow

PYTHON ?= python3
.PHONY: differential
differential:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS)
	$(PYTHON) tests/differential.py
	$(PYTHON) tests/alignments.py
	$(PYTHON) tests/readable.py

.PHONY: bench bench-oracles
bench:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS)
	$(PYTHON) tests/bench.py
bench-oracles:
	$(PYTHON) tests/bench_oracles.py

LEAN ?= lean
.PHONY: prove-lean test-bridge
prove-lean:
	mkdir -p obj/lean
	$(LEAN) -DwarningAsError=true -R lean -o obj/lean/Correspondence.olean lean/Correspondence.lean
	LEAN_PATH=obj/lean $(LEAN) -DwarningAsError=true -R lean -o obj/lean/History.olean lean/History.lean
	$(LEAN) -DwarningAsError=true -R lean -o obj/lean/Merge.olean lean/Merge.lean
	LEAN_PATH=obj/lean $(LEAN) -DwarningAsError=true -R lean -o obj/lean/MergeSearch.olean lean/MergeSearch.lean
test-bridge: prove-lean
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS) test_correspondence.adb
	bin/test_correspondence --trace > obj/lean/ada.txt
	LEAN_PATH=obj/lean $(LEAN) -DwarningAsError=true --run lean/Replay.lean > obj/lean/model.txt
	cmp obj/lean/ada.txt obj/lean/model.txt
	wc -l obj/lean/ada.txt

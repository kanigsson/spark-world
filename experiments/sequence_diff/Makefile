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
	$(LEAN) -DwarningAsError=true -R lean -o obj/lean/Trace.olean lean/Trace.lean
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS) test_correspondence.adb
	bin/test_correspondence --trace > obj/lean/ada.txt
	LEAN_PATH=obj/lean $(LEAN) -DwarningAsError=true --run lean/Replay.lean > obj/lean/model.txt
	cmp obj/lean/ada.txt obj/lean/model.txt
	wc -l obj/lean/ada.txt

# Optional check of the translated edit grid. The library and its normal proof have no SPARKlib
# or translator dependency. Check the generic adapter at the character instance.
LEAN_PYTHON ?= $(PYTHON)
.PHONY: prove-grid test-grid
prove-grid: prove-lean
	$(GNATPROVE) -P bridge.gpr -j$(JOBS) -u edit_grid.ads character_grid.ads \
	  --level=2 --timeout=20 --prover=cvc5,z3 --counterexamples=off --report=fail
	GNATPROVE="$(GNATPROVE)" LEAN="$(LEAN)" $(LEAN_PYTHON) -B \
	  ../../experiments/spark_to_lean/translate.py -P bridge.gpr \
	  lean/edit_grid.ads:Flag > obj/lean/Grid.lean
	$(LEAN) -DwarningAsError=true -R obj/lean -o obj/lean/Grid.olean obj/lean/Grid.lean
	LEAN_PATH=obj/lean $(LEAN) -DwarningAsError=true -R lean -o obj/lean/GridProof.olean lean/GridProof.lean

test-grid: test-bridge prove-grid
	LEAN_PATH=obj/lean $(LEAN) -DwarningAsError=true --run lean/GridReplay.lean > obj/lean/grid.txt
	cmp obj/lean/ada.txt obj/lean/grid.txt

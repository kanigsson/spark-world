include ../../tools/project.mk

GNATPROVE ?= $(SPARK_WORLD_PROVE)
# GNATprove checks generic bodies at each client instantiation.
PROOF_FLAGS = -P tests.gpr -u verify_search.adb --warnings=error --checks-as-errors=on --report=fail -j$(JOBS)
PROVERS = --level=2 --prover=z3,cvc5,altergo --timeout=8 --counterexamples=off
LEAN ?= lean
COMPARE = python3 -B ../../tools/testing/compare_runtime.py g-binsea search

.PHONY: build test test-contracts test-compat flow prove prove-lean test-bridge patch-test bench memory
build:
	$(GPRBUILD) -p -P spark_binary_search.gpr -j$(JOBS)
test:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS) test_search.adb
	bin/release/test_search
test-contracts:
	$(GPRBUILD) -p -P tests.gpr -XSEARCH_BUILD=checks -j$(JOBS) test_search.adb
	bin/checks/test_search
test-compat:
	$(GPRBUILD) -p -P tests.gpr -XSEARCH_BUILD=checks -j$(JOBS) verify_search.adb
	bin/checks/verify_search
flow:
	$(GNATPROVE) $(PROOF_FLAGS) --subdirs=flow --mode=flow
prove:
	$(GNATPROVE) $(PROOF_FLAGS) $(PROVERS)
prove-lean:
	mkdir -p obj/lean
	$(LEAN) -DwarningAsError=true -R lean -o obj/lean/Search.olean lean/Search.lean
test-bridge: prove-lean
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS) search_traces.adb
	bin/release/search_traces > obj/lean/ada.txt
	LEAN_PATH=obj/lean $(LEAN) -DwarningAsError=true --run lean/Replay.lean > obj/lean/model.txt
	cmp obj/lean/ada.txt obj/lean/model.txt
	wc -l obj/lean/ada.txt
patch-test:
	$(COMPARE)
bench:
	$(COMPARE) --mode release --samples 16 $(BENCH_ARGS)
# The painted stack probe uses the x86-64 Linux calling convention.
memory:
	$(COMPARE) --mode release --memory $(MEMORY_ARGS)

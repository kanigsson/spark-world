include ../../tools/project.mk

# All SPARK units are checked with the repository FSF prover.
GNATPROVE ?= $(SPARK_WORLD_PROVE)
PROOF = -P float_text.gpr -j$(JOBS)
# The 128-bit variable shifts and quantified text contracts can take more
# than 15 seconds per obligation on a shared host.
PROOF_TIMEOUT ?= 45

.PHONY: build flow prove
build:
	$(GPRBUILD) -p -P float_text.gpr -j$(JOBS)
flow:
	$(GNATPROVE) $(PROOF) --mode=flow
prove:
	$(GNATPROVE) $(PROOF) --level=2 --timeout=$(PROOF_TIMEOUT) --prover=cvc5,z3,altergo --counterexamples=off

.PHONY: test
test: build
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS)
	python3 tests/smoke.py
	bin/host_checks

.PHONY: test-contracts
test-contracts:
	$(GPRBUILD) -p -P tests.gpr -XFLOAT_TEXT_BUILD=contracts --subdirs=contracts -j$(JOBS)
	python3 tests/smoke.py bin/contracts/queries
	bin/contracts/host_checks

bin/oracle: tests/oracle.cpp tests/oracle.hpp
	mkdir -p bin
	$(CXX) -std=c++20 -O2 $< -o $@

.PHONY: differential
differential: test bin/oracle
	python3 tools/powers.py --check
	python3 tools/check_scaling.py bin/float_text-dump_scaling_cache
	python3 tests/differential.py
	python3 tests/specification.py

# Compose the compiled table certificates with the exact rational cell model.
# The SMT queries use the Z3 command-line interface and check each answer.
Z3 ?= z3
.PHONY: roundtrip-model
roundtrip-model:
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS) float_text-dump_scaling_cache.adb
	python3 tools/check_scaling.py bin/float_text-dump_scaling_cache
	python3 tools/check_roundtrip.py "$(Z3)"

.PHONY: bench
bench: build
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS)
	python3 tests/bench.py

# Manual arithmetic lemma for the first non-exact cache row. The Why3 Coq
# driver uses coqtop and the certificate modules are built with matching coqc.
.PHONY: prove-tenth
prove-tenth:
	python3 tools/prove_tenth.py --gnatprove "$(GNATPROVE)" --jobs $(JOBS) --timeout $(PROOF_TIMEOUT)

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
	COQPATH="$(abspath $(COQ_DIR))$${COQPATH:+:$$COQPATH}" $(GNATPROVE) $(PROOF) --level=2 --timeout=$(PROOF_TIMEOUT) --prover=cvc5,z3,altergo --counterexamples=off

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
prove-tenth: prove-cache
	python3 tools/prove_tenth.py --gnatprove "$(GNATPROVE)" --jobs $(JOBS) --timeout $(PROOF_TIMEOUT)

# Coq checks the two alignment regimes for all powers. Build the integer
# modules once and replay the generated word and lookup obligations.
COQ_DIR = obj/coq
COQ_OBJECTS = $(addprefix $(COQ_DIR)/,FloorSum.vo CacheRow.vo CacheBounds.vo CachePacking.vo CacheScaling.vo CacheCertificate.vo AllScales.vo RoundingWindow.vo FormatterGrid.vo FormatterProjection.vo ParserCell.vo DecimalUnits.vo ParserGrid.vo)
$(COQ_DIR)/%.vo: coq/%.v
	mkdir -p $(COQ_DIR)
	cd $(COQ_DIR) && coqc -Q . '' -o $*.vo $(abspath $<)
$(COQ_DIR)/CacheRow.vo: $(COQ_DIR)/FloorSum.vo
$(COQ_DIR)/CacheBounds.vo $(COQ_DIR)/CachePacking.vo $(COQ_DIR)/CacheScaling.vo $(COQ_DIR)/CacheCertificate.vo: $(COQ_DIR)/CacheRow.vo
$(COQ_DIR)/AllScales.vo: $(COQ_DIR)/CacheCertificate.vo $(COQ_DIR)/CacheScaling.vo
$(COQ_DIR)/RoundingWindow.vo: $(COQ_DIR)/CacheRow.vo
$(COQ_DIR)/FormatterGrid.vo: $(COQ_DIR)/RoundingWindow.vo
$(COQ_DIR)/FormatterProjection.vo: $(COQ_DIR)/FormatterGrid.vo
$(COQ_DIR)/ParserCell.vo: $(COQ_DIR)/RoundingWindow.vo
$(COQ_DIR)/DecimalUnits.vo: $(COQ_DIR)/ParserCell.vo $(COQ_DIR)/FormatterProjection.vo
$(COQ_DIR)/ParserGrid.vo: $(COQ_DIR)/DecimalUnits.vo
.PHONY: prove-cache
prove-cache: $(COQ_OBJECTS)
	PYTHONDONTWRITEBYTECODE=1 python3 tools/prove_cache.py "$(GNATPROVE)" "$(JOBS)" "$(PROOF_TIMEOUT)"
prove: prove-cache

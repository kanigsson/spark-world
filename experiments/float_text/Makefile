include ../../tools/project.mk

GNATPROVE ?= gnatprove
PROOF = -P float_text.gpr -j$(JOBS)

.PHONY: build flow prove
build:
	$(GPRBUILD) -p -P float_text.gpr -j$(JOBS)
flow:
	$(GNATPROVE) $(PROOF) --mode=flow
prove:
	$(GNATPROVE) $(PROOF) --level=2 --timeout=10 --prover=cvc5,z3 --counterexamples=off

.PHONY: test
test: build
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS)
	python3 tests/smoke.py

bin/oracle: tests/oracle.cpp
	mkdir -p bin
	$(CXX) -std=c++20 -O2 $< -o $@

.PHONY: differential
differential: test bin/oracle
	python3 tools/powers.py --check
	python3 tests/differential.py

include ../../tools/project.mk

PYTHON ?= python3
LEAN ?= lean
GNATPROVE ?= gnatprove
export GNATPROVE

.PHONY: build test prove flow
build:
	mkdir -p example/obj
	$(PYTHON) -B translate.py -P example/demo.gpr example/switches.ads:Lemma_Open > example/obj/Generated.lean
	cd example/obj && $(LEAN) -DwarningAsError=true -o Generated.olean Generated.lean

prove: build
	LEAN_PATH=example/obj $(LEAN) -DwarningAsError=true example/Proof.lean

flow:
	$(GNATPROVE) -P example/demo.gpr --mode=flow

test:
	LEAN=$(LEAN) $(PYTHON) -B test.py

include ../../tools/project.mk

PYTHON ?= python3
LEAN ?= lean
GNATPROVE ?= gnatprove
export GNATPROVE LEAN

.PHONY: build test prove flow
build:
	mkdir -p example/obj
	$(PYTHON) -B translate.py -P example/demo.gpr example/switches.ads:Lemma_Open > example/obj/Generated.lean
	cd example/obj && $(LEAN) -DwarningAsError=true -o Generated.olean Generated.lean
	$(PYTHON) -B translate.py -P example/demo.gpr example/signals.ads:Lemma_Disabled > example/obj/Signals.lean
	cd example/obj && $(LEAN) -DwarningAsError=true -o Signals.olean Signals.lean
	$(PYTHON) -B translate.py -P example/demo.gpr example/offsets.ads:Lemma_Distance > example/obj/Offsets.lean
	cd example/obj && $(LEAN) -DwarningAsError=true -o Offsets.olean Offsets.lean
	$(PYTHON) -B translate.py -P example/demo.gpr example/histories.ads:Lemma_Append > example/obj/Histories.lean
	cd example/obj && $(LEAN) -DwarningAsError=true -o Histories.olean Histories.lean
	$(PYTHON) -B translate.py -P example/demo.gpr example/counters.ads:Lemma_Wrap > example/obj/Counters.lean
	cd example/obj && $(LEAN) -DwarningAsError=true -o Counters.olean Counters.lean
	$(PYTHON) -B translate.py -P example/demo.gpr example/cycles.ads:Lemma_Advance > example/obj/Cycles.lean
	cd example/obj && $(LEAN) -DwarningAsError=true -o Cycles.olean Cycles.lean
	$(PYTHON) -B translate.py -P example/demo.gpr example/lookups.ads:Lemma_Read > example/obj/Lookups.lean
	cd example/obj && $(LEAN) -DwarningAsError=true -o Lookups.olean Lookups.lean
	$(PYTHON) -B translate.py -P example/demo.gpr example/indices.ads:Lemma_Clear > example/obj/Indices.lean
	cd example/obj && $(LEAN) -DwarningAsError=true -o Indices.olean Indices.lean
	$(PYTHON) -B translate.py -P example/demo.gpr example/recursion.ads:Any_Set example/recursion.ads:Remaining > example/obj/Recursion.lean
	cd example/obj && $(LEAN) -DwarningAsError=true -o Recursion.olean Recursion.lean
	$(PYTHON) -B translate.py -P example/demo.gpr example/characters.ads:Lemma_Read > example/obj/Characters.lean
	cd example/obj && $(LEAN) -DwarningAsError=true -o Characters.olean Characters.lean

prove: build
	LEAN_PATH=example/obj $(LEAN) -DwarningAsError=true example/Proof.lean
	LEAN_PATH=example/obj $(LEAN) -DwarningAsError=true example/SignalsProof.lean
	LEAN_PATH=example/obj $(LEAN) -DwarningAsError=true example/OffsetsProof.lean
	LEAN_PATH=example/obj $(LEAN) -DwarningAsError=true example/HistoriesProof.lean
	LEAN_PATH=example/obj $(LEAN) -DwarningAsError=true example/CountersProof.lean
	LEAN_PATH=example/obj $(LEAN) -DwarningAsError=true example/CyclesProof.lean
	LEAN_PATH=example/obj $(LEAN) -DwarningAsError=true example/LookupsProof.lean
	LEAN_PATH=example/obj $(LEAN) -DwarningAsError=true example/IndicesProof.lean
	LEAN_PATH=example/obj $(LEAN) -DwarningAsError=true example/RecursionProof.lean
	LEAN_PATH=example/obj $(LEAN) -DwarningAsError=true example/CharactersProof.lean

flow:
	# Analyze the examples and use the installed SPARKlib contracts.
	$(GNATPROVE) -P example/demo.gpr --mode=flow --no-subprojects

test:
	LEAN=$(LEAN) $(PYTHON) -B test.py

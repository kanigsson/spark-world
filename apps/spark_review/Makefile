include ../../tools/project.mk

GNATPROVE ?= $(SPARK_WORLD_PROVE)
CORE_UNITS := review_assembly-diffs.adb review_assembly.adb review_text.adb review_navigation.adb review_style.adb
.PHONY: build test prove prove-core flow
build:
	$(GPRBUILD) -p -P spark_review.gpr -j$(JOBS)
test: build
	python3 tests/test_review.py
prove-core:
	$(GNATPROVE) -P review_core.gpr --subdirs=review-proof -u $(CORE_UNITS) --level=2 --timeout=20 --prover=cvc5,z3 --warnings=error --checks-as-errors=on -j$(JOBS)
# Dependency gates keep their own declared functional/Silver boundaries.
prove: prove-core
	$(MAKE) -C ../../apps/spark_diff prove
	$(MAKE) -C ../../libs/tui prove
	$(MAKE) -C ../../libs/source_syntax prove
	$(MAKE) -C ../../libs/git_changes prove
	$(MAKE) -C ../../libs/tui_term prove
flow:
	$(GNATPROVE) -P review_core.gpr --subdirs=review-proof -u $(CORE_UNITS) --mode=flow --warnings=error -j$(JOBS)

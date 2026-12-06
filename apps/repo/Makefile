include ../../tools/project.mk

GNATPROVE ?= $(SPARK_WORLD_PROVE)
.PHONY: build test prove flow
build:
	$(GPRBUILD) -p -P repo.gpr -j$(JOBS)
	cp repo bin/repo
test: build
	python3 tests/test_repo.py
prove:
	$(GNATPROVE) -P repo_core.gpr --subdirs=repo-proof -u repo_text.adb repo_edits.adb repo_search.adb --level=2 -j$(JOBS)
flow:
	$(GNATPROVE) -P repo_core.gpr --subdirs=repo-proof -u repo_text.adb repo_edits.adb repo_search.adb --mode=flow -j$(JOBS)

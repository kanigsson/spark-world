include ../../tools/project.mk

GNATPROVE ?= $(abspath $(SPARK_WORLD_PROVE))

.PHONY: build test prove flow
build:
	./scripts/build.sh
test:
	./scripts/test.sh
prove:
	GNATPROVE=$(GNATPROVE) ./scripts/prove.sh
flow:
	$(GNATPROVE) -P git_changes_proof.gpr --no-subprojects --mode=flow -j$(JOBS)

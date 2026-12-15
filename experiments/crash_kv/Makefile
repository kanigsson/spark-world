include ../../tools/project.mk
# Both implementations prove with the repository-pinned prover.
GNATPROVE ?= $(SPARK_WORLD_PROVE)
BACKEND ?= shadow
.PHONY: build test prove flow generate
build:
	$(GPRBUILD) -P crash_kv.gpr -XBACKEND=$(BACKEND) -j$(JOBS)
generate:
	python3 scripts/expand.py
prove:
	python3 scripts/expand.py --check
	$(GNATPROVE) -P crash_kv.gpr -XBACKEND=$(BACKEND) --level=2 -j$(JOBS) -u store.adb recovery.ads kv_model.ads volatile_store.adb clients.adb
flow:
	$(GNATPROVE) -P crash_kv.gpr -XBACKEND=$(BACKEND) --mode=flow -j$(JOBS) -u store.adb recovery.ads kv_model.ads volatile_store.adb clients.adb
test:
	$(MAKE) build BACKEND=shadow
	$(MAKE) build BACKEND=journal
	python3 tests/crashes.py
.PHONY: negative
negative:
	python3 scripts/negative.py --prover $(GNATPROVE)

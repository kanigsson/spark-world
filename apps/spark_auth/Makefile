include ../../tools/project.mk

# All policy and state units must pass on the repository's pinned prover.
GNATPROVE ?= $(SPARK_WORLD_PROVE)
PROOF = $(GNATPROVE) -P spark_auth_core.gpr -U -j$(JOBS) --checks-as-errors=on
.PHONY: build test proxy-test prove flow
# No build tree or compiler search paths in the deployed ELF.
build:
	$(GPRBUILD) -R -p -P spark_auth.gpr -j$(JOBS)
	cp spark-authctl bin/
proxy-test:
	python3 tests/proxy.py
test: build proxy-test
	$(GPRBUILD) -p -P tests.gpr -j$(JOBS)
	bin/core_tests
	python3 tests/service.py
prove:
	$(PROOF) --level=2
flow:
	$(PROOF) --mode=flow
.PHONY: browser-test bench
browser-test: test-clock
	python3 tests/browser.py
bench: build
	python3 tests/load.py

# A separate binary lets the browser test move past deadlines in seconds.
.PHONY: test-clock
# Use the same compiler as GPRbuild even if there is no system cc.
CC = gcc
test-clock: build
	$(CC) -c tests/test_clock.c -o obj/test_clock.o
	$(GPRBUILD) -R -p -P spark_auth.gpr -o clock_test -largs $(CURDIR)/obj/test_clock.o -Wl,--wrap=auth_now

# Package only release executables, documentation and the server-side checks.
# Never include credentials, the clock-test binary or a developer's local.mk.
.PHONY: bundle
bundle: test flow prove format-check browser-test bench
	caddy validate --config deploy/Caddyfile
	readelf -d bin/spark_auth > obj/elf.dynamic
	! grep -E 'RPATH|RUNPATH' obj/elf.dynamic
	nm bin/spark_auth > obj/elf.symbols
	! grep __wrap_auth_now obj/elf.symbols
	tar -czf bin/spark-auth.tar.gz --transform='s,^,spark-auth/,' \
	    bin/spark_auth bin/spark-authctl README.md PROTOCOL.md DEPLOY.md \
	    deploy/Caddyfile deploy/check-edge deploy/global.caddy deploy/protected.caddy \
	    deploy/spark-auth@.service \
	    tests/proxy.py tests/service.py tests/load.py -C ../.. LICENSE
	cd bin && sha256sum spark-auth.tar.gz > spark-auth.tar.gz.sha256

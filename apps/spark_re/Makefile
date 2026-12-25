#  The repository-wide preamble: the developer's own overrides, the tool pins,
#  the shared defaults and the format targets. Must come first.
include ../../tools/project.mk

#  Pinned: this project proves clean under the pinned prover, so it states
#  which prover that is rather than trusting PATH. See tools/toolchain.mk.
GNATPROVE ?= $(SPARK_WORLD_PROVE)
.PHONY: build test test-contracts bench flow prove prove-generic prove-client prove-front
build:
	$(GPRBUILD) -P tools.gpr -j$(JOBS)
test: build
	bin/test_regex
	bin/test_front
	python3 tests/test_cli.py
	python3 tests/test_rg.py
	python3 tests/test_matcher.py
#  Assertions follow the build mode, so both the library and the vendored
#  CLI support crate must be switched over together.
CHECKS_VARS = -XSPARK_RE_BUILD=checks -XSPARK_CLI_BUILD=checks
test-contracts:
	$(GPRBUILD) -P tools.gpr $(CHECKS_VARS) -j$(JOBS)
	bin/checks/test_regex
	bin/checks/test_front
	SPARK_GREP=bin/checks/spark-grep python3 tests/test_cli.py
	SPARK_RG=bin/checks/spark-rg python3 tests/test_rg.py
	SPARK_MATCHER_TEST=bin/checks/test_matcher python3 tests/test_matcher.py
#  Use release code for all three engines. Only the benchmark loads files.
bench:
	$(GPRBUILD) -P tools.gpr -j$(JOBS) bench_regex.adb
	bin/bench_regex src/*.ad?
flow:
	$(GNATPROVE) -P spark_re.gpr --mode=flow -j$(JOBS)
prove:
	$(GNATPROVE) -P spark_re.gpr --level=4 --counterexamples=off -j$(JOBS)

#  A separate instantiation checks the kernel with symbolic storage
#  limits. Keep the proof reports independent of the default instance.
#  Set both tools.gpr timeouts explicitly. Otherwise the imported
#  ore project can supply its 180-second timeout even for a unit run.
prove-generic:
	$(GNATPROVE) -P tools.gpr --subdirs=generic -u verify_budgets.ads proof_budgets.adb \
	  --level=4 --timeout=60 --counterexamples=off --warnings=error --checks-as-errors=on -j$(JOBS)

#  Check a complete call sequence using only the public interface.
#  Keep a separate object directory so reports for other tools.gpr
#  dependencies cannot contribute stale checks to this unit-only run.
prove-client:
	$(GNATPROVE) -P tools.gpr --subdirs=client -u verify_client.adb \
	  --level=2 --timeout=10 --warnings=error --checks-as-errors=on -j$(JOBS)

#  Shared front-end decisions have no dependency on the regex engine.
#  Level 2 discharges their contracts in a few seconds.
prove-front:
	$(GNATPROVE) -P common/grep_front/grep_front.gpr --level=2 -j$(JOBS)

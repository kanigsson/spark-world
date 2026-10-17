#  The repository-wide preamble: the developer's own overrides, the tool pins,
#  the shared defaults and the format targets. Must come first.
include ../../tools/project.mk

#  Pinned: this project proves clean under the pinned prover, so it states
#  which prover that is rather than trusting PATH. See tools/toolchain.mk.
GNATPROVE ?= $(SPARK_WORLD_PROVE)

#  The proof runs at one job per core comfortably; the default here leaves
#  the machine usable while it does.
PROVE_JOBS ?= 8

#  Where the text of RFC 7932 is, for regenerating the tables.
RFC7932 ?= rfc7932.txt

.PHONY: build test test-diff bench bench-lib flow prove tables
build:
	$(GPRBUILD) -P brotli.gpr -j$(JOBS)
	$(GPRBUILD) -P brotli_cli.gpr -j$(JOBS)

#  The unit tests run against the debug library, with language checks on and
#  proof contracts off; see debug.adc.
test:
	$(GPRBUILD) -P tests/tests.gpr -XMODE=debug -j$(JOBS)
	cd tests && ./test_brotli

#  Needs the reference `brotli` CLI on PATH. Runs the debug build of the CLI,
#  so that a language check the proof missed would show as a crash.
FUZZ ?= 5000
test-diff:
	$(GPRBUILD) -P brotli_cli.gpr -XMODE=debug -j$(JOBS)
	python3 tests/run_diff.py --fuzz $(FUZZ)

#  Throughput against the reference `brotli` CLI, which must be on PATH. The
#  harness is built with the release library, as bin/brotli is.
bench: build
	$(GPRBUILD) -P bench/bench.gpr -j$(JOBS)
	python3 bench/run_bench.py

#  In-process streaming versus one-shot throughput, without CLI/I/O timings.
bench-lib:
	$(GPRBUILD) -P bench/bench.gpr -j$(JOBS)
	python3 bench/run_bench.py --library-only

flow:
	$(GNATPROVE) -P brotli.gpr --mode=flow -j$(PROVE_JOBS)

#  --no-subprojects leaves Ore to its own proof run. It does read the flow
#  information GNATprove left under Ore's lib/; if a different GNATprove
#  wrote that, the run stops on an "inconsistent spark version" and the
#  fix is to prove or clean Ore with the prover used here.
prove:
	$(GNATPROVE) -P brotli.gpr -j$(PROVE_JOBS) --no-subprojects

#  Regenerate the RFC tables. Fetch the RFC text first, e.g. from
#  https://www.rfc-editor.org/rfc/rfc7932.txt, and point RFC7932 at it.
tables:
	python3 scripts/gen_tables.py $(RFC7932) src

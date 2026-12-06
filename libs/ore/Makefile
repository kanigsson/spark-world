include ../../tools/project.mk

# Use the development prover on PATH for the bit routines. See AGENTS.md for replay results.
GNATPROVE ?= gnatprove

.PHONY: build test prove flow
build:
	$(GPRBUILD) -P ore_lib.gpr -j$(JOBS)

test: build
	$(GPRBUILD) -P tests/runtime/runtime_tests.gpr -j$(JOBS)
	obj/runtime_tests/byte_buffer_tests
	obj/runtime_tests/bit_tests
	obj/runtime_tests/bit_cursor_tests
	$(GPRBUILD) -P tests/restrictions/restriction_smoke.gpr -XORE_BUILD_MODE=restrictions -j$(JOBS)
	obj/restriction_smoke/restriction_smoke

# ore.gpr includes the proof clients and sets the timeout for 64-bit masks.
prove:
	$(GNATPROVE) -P ore.gpr --checks-as-errors=on -j$(JOBS)

flow:
	$(GNATPROVE) -P ore.gpr --mode=flow -j$(JOBS)

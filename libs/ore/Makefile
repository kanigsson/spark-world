include ../../tools/project.mk

# Use the development prover on PATH for the bit routines. See AGENTS.md for replay results.
GNATPROVE ?= gnatprove

.PHONY: build test prove flow
build:
	$(GPRBUILD) -P ore_lib.gpr -j$(JOBS)

test: build
	$(GPRBUILD) -P tests/runtime/runtime_tests.gpr -j$(JOBS)
	obj/runtime_tests/text_tests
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

# Replay the text operations without taking on the separate bit proof.
TEXT_UNITS := ore.ads ore-characters.ads ore-integers.adb ore-images.adb ore-decimals.adb decimal_round_trip.adb \
              ore-base64.adb base64_round_trip.adb ore-records.adb record_split.adb
.PHONY: prove-text test-text
prove-text:
	$(FSF_PROVE) -P ore.gpr --subdirs=ore-text -u $(TEXT_UNITS) --checks-as-errors=on --timeout=12 -j$(JOBS)

test-text: check-fsf-compiler
	$(GPRBUILD) -P tests/runtime/runtime_tests.gpr --subdirs=fsf -j$(JOBS) text_tests.adb
	obj/runtime_tests/fsf/text_tests

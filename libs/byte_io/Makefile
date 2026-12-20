include ../../tools/project.mk

.PHONY: build test prove flow
build: check-fsf-compiler
	$(GPRBUILD) -P byte_io.gpr -j$(JOBS)
test: check-fsf-compiler
	$(GPRBUILD) -P tests/transfer_tests.gpr --subdirs=fsf -j$(JOBS)
	python3 tests/test_transfer.py
prove:
	$(FSF_PROVE) -P byte_io.gpr --subdirs=fsf --level=2 --checks-as-errors=on -j$(JOBS)
flow:
	$(FSF_PROVE) -P byte_io.gpr --subdirs=fsf --mode=flow -j$(JOBS)

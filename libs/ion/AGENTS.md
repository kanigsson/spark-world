# ion

Binary Ion 1.0 codec and text writer. The core is SPARK: Silver means runtime
safety, initialization/data flow and termination, not functional correctness.
Conformance is checked independently against Amazon Ion and its test corpus.

No heap, recursion, OS access or package state in src/. Input and output
buffers belong to the caller. Limits and malformed input are statuses; never
narrow an arbitrary-precision number silently. UTF-8 belongs to unicode_text.

Use make build, test, prove and flow. Tests run with assertions enabled.
The display app owns OS stream I/O. Keep transport and presentation policy out
of this library. Text input and a general Ion Schema validator are deferred.

make prove uses SPARKLIB_EXTERNALLY_BUILT=true, as unicode_text does: SPARKlib
is installed with the pinned prover. Whole-dependency analysis currently has
three unproved range checks in SPARKlib's floating-point lemmas. Record those
as upstream checks; the Silver claim and strict checks-as-errors target cover
the Ion sources. No check in Ion is suppressed or justified.

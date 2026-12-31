# fast_strings

Keep the shipped package in proved SPARK. Search results are slice indices,
so test non-unit lower bounds and an upper bound of Positive'Last. A final
match there leaves no room for a one-past-the-end index.

Check generated code and run `make test-native bench` after changing a hot
loop. In particular, changing the unconditional case-conversion assignments
to conditional stores can prevent vectorization. Keep C confined to the
benchmark and use byte-sized operands for comparisons.

Use `make test-transform prove-transform` for paths, buffers and
rewriting. Keep matched replacements atomic on short writes. The ghost
procedures Compose and Unique relate chunk results to whole input.
Recheck text_templates and ini_settings when shared contracts change.

Keep the root and validation dependencies pure. FS_Codecs is internal.
The portable validator's Equivalent lemma connects the old byte rules to
the shared scalar parser. Test both backends and both contract modes when
changing validation or conversion. The reference decoder in tests must
stay independent. Run `make bench-unicode` for Unicode comparisons. Keep
C++ and external Unicode dependencies confined to that benchmark.

The trusted x86 boundary consists of CPU detection and individual
intrinsics. Keep vector_type private to register types. GNAT miscompiled
a dynamic aggregate with that attribute on Bytes. Direct contracts on
the imports lose PALIGNR's immediate operand. Keep the aligned value
conversions and constant-offset proof loops. The dispatcher, table
elaboration and portable fallback must run at the baseline. Keep SSE and
AVX2 instances out of line and check disassembly after flag changes.

Preserve the sentinel even on exact vector multiples. The sixteenth byte
has no end bit, so seven pairs and the start of a triple need a separate
lead check. Keep the two AVX2 histories distinct and test upper-bound
slices. UTF16_Model.Decoded must remain independent of the SIMD layouts.

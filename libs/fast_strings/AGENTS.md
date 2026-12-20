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

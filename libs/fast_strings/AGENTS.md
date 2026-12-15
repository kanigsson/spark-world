# fast_strings

Keep the shipped package in proved SPARK. Search results are slice indices,
so test non-unit lower bounds and an upper bound of Positive'Last. A final
match there leaves no room for a one-past-the-end index.

Check generated code and run `make test-native bench` after changing a hot
loop. In particular, changing the unconditional case-conversion assignments
to conditional stores can prevent vectorization. Keep C confined to the
benchmark and use byte-sized operands for comparisons.

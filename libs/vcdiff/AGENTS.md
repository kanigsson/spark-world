# vcdiff

Keep the encoder's wire profile interoperable with the RFC default code table.
The general decoder resets both address caches for each window. Its COPY
source may be a dictionary, a prior target window, or the bytes being written.

The round-trip theorem calls the public encoder and decoder on the serialized
patch. Keep the ghost byte model out of performance builds. Use `make interop`
for an external wire check and `make bench` for separate index and encode
timings. The benchmark allocates the index and its workspace on the heap.
The `--legacy-index` comparison uses the spark-sais function and needs a
larger primary stack.

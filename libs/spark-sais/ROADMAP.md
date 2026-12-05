# Roadmap

- [libsais bindings](roadmap/libsais-bindings.md)
- Bad memory usage
- Explore a low-memory BWT encoder for embedded targets, starting with classical
  BWT. Preserve the SPARK correctness guarantees and specify the maximum RAM
  needed for a given block size, including input, output, stack and workspace.
  Benchmark the encoding-time cost against the current encoder.
